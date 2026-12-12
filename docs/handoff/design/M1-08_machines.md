# M1-08 · Processing v1: design (binding for the packets)
Card: `docs/tasks/M1_vertical_slice.md` § M1-08. Read: GDD §8.4, CONTENT §4, TECH §3.2 and §4, design M1-06 §6 (jobs and hauling).

## 1. What exists already
- **Content:**
  - `MachineDef` (`data/machines.json`): `recipe_group`, `minutes` (one batch), `needs_operator`, size, cost and running cost.
  - `RecipeDef` (`data/recipes.json`): `group`, `inputs` and `outputs` as `ItemAmount` (`item`, `qty`, `chance`).
  - `ContentDB.recipes_in_group(group)`.
  - The machines are `fillet_station` (2×1, 10 min per fish, operator), `rice_mill` (2×2, 30 min, operator), and the kitchen stations, which M1-11 uses.
  - The recipes are `fillet_salmon` (1 salmon → 12 `salmon_portion` + 2 `fish_scraps` + 3 `salmon_roe` at 30 %) and `mill_rice` (10 `paddy_rice` → 8 `rice` + 2 `rice_bran`).
- **World and items:**
  - Machines are placeables: `PlaceStructureCommand` places them, and they appear in `WorldGrid.structures()`.
  - `ItemHolderSystem` with `ItemBuffer`: roles INPUT, OUTPUT, STORE and LOOSE; `Inventory.take`, `put` and `room`; `holders_at` finds buffers by tile.
  - `TickOrder.MACHINES` = 700.
- **Staff (M1-06):**
  - `Job.OPERATE` (role `processor`; only the Owner can do it in M1, because CONTENT has no processor wage) and `Job.HAUL` in two legs.
  - `JobProducers` scans every 25 ticks. `JobWork.goals` gives the work tiles around a target structure, `JobWork.work_minutes` gives the work time, and `JobWork.finish` does the effect.
  - `StaffFastForward` runs jobs through `JobWork.finish`.

## 2. MachineSystem (`src/sim/machines/`)
- **`MachineState`** (`machine_state.gd`, RefCounted, `to_dict`/`from_dict`), with these fields:
  - `id` (= structure id), `map_id`, `origin`, `def_id`
  - `input: ItemBuffer` (INPUT) and `output: ItemBuffer` (OUTPUT). Both use climate `Freshness.AMBIENT`, cell `origin` and owner `id`. Capacity comes from the new optional `MachineDef` fields `input_crates` and `output_crates`, default 4 each; no data change is needed for the two M1 machines.
  - `recipe_id: StringName` (the batch in progress, or `&""`)
  - `progress_min: float` (used by machines without an operator; ExactFloat in saves)
  - `status: StringName`
  - `batches: int` (total batches done, saved, for tests and metrics)
- **Status constants:** `WORKING := &"working"`, `IDLE := &"idle"`, `NO_INPUT := &"no_input"`, `OUTPUT_FULL := &"output_full"`, `NO_STAFF := &"no_staff"`, `BROKEN := &"broken"` (unused until M2).
- **`MachineSystem`** (`machine_system.gd`, `extends ItemHolderSystem`, id `&"machines"`, order `TickOrder.MACHINES`):
  - **Lifecycle:** it syncs from the grid on the first tick and from `structure_placed`/`structure_removed` events, the way `DockSystem` does: a structure whose def is a `MachineDef` with a non-empty `recipe_group` gets a state. Add `machine_at(world, map, cell)`, which registers lazily like `DockSystem.dock_at`, and call it from `DebugSpawnItemsCommand.apply`.
  - **Removal:** close both buffers and `Inventory.drop_loose` everything at the origin. Nothing is lost.
  - **`item_buffers(id)`** returns `[input, output]`, and **`all_item_buffers()`** returns every machine's buffers by id.
  - **`pick_recipe(world, m) -> RecipeDef`:** the first recipe of the group, by id, whose inputs are all in `m.input`. Keep it a method of its own: M1-11 replaces the choice with line demand.
  - **`can_run(world, m, r) -> String`:**
    - `""` when the inputs are present and the output has room for every output at its full qty, chance outputs included
    - otherwise `"No input"` or `"Output full"`
  - **`run_batch(world, m, r)`:**
    - take the inputs
    - make the outputs: fixed outputs always; a chance output when `world.rng(&"machines").randf() < chance`
    - output grade = the lowest input grade, freshness = the lowest input freshness
    - put them into `m.output` (`can_run` guarantees room)
    - `batches += 1`, and push `&"machine_batch_done"` (entity id, data `{"map", "recipe", "outputs": [{"item", "qty"}...]}`)
  - **Tick:**
    - **without an operator:** with a runnable recipe, `progress_min += dt`. When it reaches `def.minutes`, call `run_batch` and reset. Without one, progress stays.
    - **with an operator:** nothing advances here. The operate job does the batch (§3).
    - **status:** recompute it, and push `&"machine_status"` (entity id, data `{"map", "status"}`) only when it changes.
  - **Status rule, in this order:**
    1. `WORKING`: an operator machine has its operate job reserved by a member in `WORKING`; a machine without an operator has `progress_min > 0` and can run.
    2. `OUTPUT_FULL`: some recipe has its inputs, but no recipe can run.
    3. `NO_INPUT`: no recipe has its inputs.
    4. `NO_STAFF`: an operator machine that can run has an operate job that is not reserved.
    5. `IDLE`: otherwise (an operator is on the way).
  - **Fast-forward:**
    - without an operator: `k = min(runnable batches, floor((progress + dt) / minutes))` batches in a row
    - with an operator: nothing here, because `StaffFastForward` runs the operate jobs
  - **Save:** the states with their buffers. `load_state` must accept `{}`.

## 3. Operators (operate jobs)
- **`JobProducers._scan_machines`,** per map and by id: a machine that needs an operator and has a runnable recipe (`can_run == ""`) gets `Job.OPERATE`, posted with target the machine id and cell its origin.
- **`JobWork`:**
  - `command_for` stays null for OPERATE, and `check` returns `can_run` for OPERATE
  - `goals`: the default target-structure rule (work tiles around it)
  - `work_minutes`: `def.minutes`
  - `finish`: `MachineSystem.of(world).operate(world, machine_id)` → `can_run` again, then `run_batch`, then `""`, or the reason
- **Owner only in M1:** `Job.ROLE_FOR[operate]` is `processor`, and nobody with that role can be hired. `best_for` gives the Owner every role, so the Owner operates.
- **Priority** `"operate": 45` and work minutes in data: add `"operate"` to `staff.job_priority` only. Work time comes from the machine, so `staff.work_minutes` doesn't get it.

## 4. Inputs: adjacent loose crates and porter hauls
- **Pull:** every `staff.scan_interval_ticks` ticks (the same cadence as the producers), each machine pulls from loose piles on the ring of tiles around its rect (`Rect2i.grow(1)` minus the rect, by row then column):
  - only items some recipe of its group uses
  - up to `Inventory.room(input, item)`
  - through `Inventory.take` and `Inventory.put`, so the events fire and nothing is lost
- **Feed hauls,** posted by `JobProducers._scan_machines`:
  - **When:** for each machine and each input item of its first recipe (by id), the input holds less than 2 × the recipe qty
  - **Source:** the nearest STORE, OUTPUT or LOOSE buffer on the same map (Manhattan, then the lowest owner id) that holds the item and isn't the machine's own buffer
  - **The job:** a haul with payload `{"item", "role": <source role>, "to": origin, "to_owner": machine id, "to_role": "input"}`
- **`JobWork._haul`,** leg 1: find the target by `to_owner` and `to_role` (default `"store"`, so P02d's hauls are unchanged). Rename `_store_of` to `_target_buffer(world, map, owner, role)`.
- **STORE buffers are haul sources only for feed hauls.** The generic haul scan (OUTPUT/LOOSE → STORE) is unchanged, so storages never ping-pong.
- **Outputs need nothing new:** machine OUTPUT buffers are already haul sources, so the porter (or Owner) carries portions and rice to storage.
- **Interface for M2-04 ports:** belts will use `Inventory.put`/`take` on `input`/`output` through `holders_at`. Note this in the card. No new interface is needed.

## 5. View (later packet)
- **`MachineView`:** one model per machine (the models don't exist yet, see §6), a working animation (a bob or spin while `WORKING`), a status icon over a stopped machine (ART §9 shapes: circle = working, triangle = warning for no input or no staff, octagon = stopped for output full), and an output pop on `machine_batch_done`.
- `StructurePlaceholders` skips machines that `MachineView.draws`.

## 6. Open item for the orchestrator
The `fillet_station` and `rice_mill` models don't exist (`assets/models/` only has the kitchen stations and `machine_stand`). Blender isn't installed on this machine. Either install Blender 5.3 and add procedural models to a new `asset_src/blender/farm_machines/` script, or let the view packet use `machine_stand` plus a tinted box as a stand-in until then. The sim packets don't depend on this.

## Packet plan
- **P03a:** MachineDef capacity fields, MachineState, MachineSystem core (lifecycle, buffers, recipe pick, run_batch, the no-operator tick, status, events, removal, save, the FF of no-operator machines), and its tests. Use a test fixture machine without an operator.
- **P03b:** operate jobs, feed hauls with `to_role`, the adjacent pull, the status from staff, and the card's acceptance tests (recipe timing, buffer limits, full output stops without losses, the operator requirement). Also `scenarios/machines.json`.
- **P03c:** MachineView, status icons, output pops and screenshots, after the model decision.
