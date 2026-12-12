# P03a · M1-08 · MachineSystem core (recipes, buffers, batches, status)
Branch: `task/M1-08-machines`. The orchestrator creates it from main once M1-06 is merged. Size: M.
Design: `docs/handoff/design/M1-08_machines.md` §2. It is binding; read all of it first, then §1 for what exists.

## Goal
Machines run recipes from data, with input and output buffers, a status, and events for the view. This packet covers the machine side only. Operators, hauls and the adjacent pull come in P03b.

Write the tests first. Commit after each step.

## Verified facts
- `ContentDB.machine(id) -> MachineDef`; `all_machines()`; `recipes_in_group(group) -> Array[RecipeDef]` (sorted by id? check, and sort by id yourself if not).
- `RecipeDef.inputs`/`outputs: Array[ItemAmount]`. Read `src/core/content/defs/recipe_def.gd` and the ItemAmount def for the field names (`item`, `qty`, `chance`).
- `MachineDef` (`src/core/content/defs/machine_def.gd`): `recipe_group`, `minutes`, `needs_operator`, `size`, plus its `read`. Optional fields are read the way `BuildingDef` reads its optional ones.
- `ItemBuffer.create(role, map, cell, owner, climate, capacity)`. Capacity is in crates; read `item_buffer.gd` lines 60–90 to confirm. Also `take`, `add`, `room_for`, `units`, `items()`, `take_all()`, `closed`, `to_dict`/`from_dict`.
- `Inventory.take/put/room/drop_loose` (static, `src/sim/items/inventory.gd`); `world.content.balance().crate_units` (10).
- **Pattern to copy:** `src/sim/logistics/dock_system.gd`
  - `ItemHolderSystem` subclass
  - `_sync` on the first tick, plus structure events
  - `dock_at` for lazy registration
  - removal drops loose
  - save/load
- `world.rng(&"machines")`: the deterministic stream. Never `randf()`.
- `DebugSpawnItemsCommand.apply` already calls `StorageSystem.storage_at` and `DockSystem.dock_at`. Add `MachineSystem.machine_at` the same way.
- **Test helpers:** `GridTestSupport.content_with_buildings(extra)` builds content with extra building entries; add a sibling `content_with_machines(extra: Array[Dictionary])` the same way. `GridTestSupport.small_world(...)` / `run(world, command)`. Read `tests/support/grid_test_support.gd`.

## Step 1: data. Commit message `M1-08: MachineDef input_crates and output_crates`
- **`MachineDef`:** add `input_crates: int = 4` and `output_crates: int = 4`, both optional, 1–20, with `##` docs.
- **CONTENT §4:** add a line under the table: `Machine buffers: 4 crates in, 4 crates out unless a machine says otherwise (M1-08).`
- **Test** in `tests/data/` (the existing machine-def test file, if there is one): the defaults are 4/4, and an explicit `"input_crates": 2` is read.

## Step 2: the system. Commit message `M1-08: MachineSystem (recipes, batches, status, events, save)`
- **New files:** `src/sim/machines/machine_state.gd` and `src/sim/machines/machine_system.gd`, exactly as design §2 says. That covers the fields, the status constants, `pick_recipe`, `can_run`, `run_batch`, the tick for machines without an operator, the status rule and events, removal, save, `machine_at`, and the fast-forward of machines without an operator.
- **Operator machines:** for now, their tick only updates the status. With no staff code yet, the WORKING check (design §2, rule 1) is a function `_operator_working(world, m) -> bool` that returns false; P03b fills it in. Leave a `## P03b:` note on it.
- **Event constants on `MachineSystem`:** `EVENT_BATCH_DONE := &"machine_batch_done"` and `EVENT_STATUS := &"machine_status"`.
- **Keep `machine_system.gd` under 400 lines.** If it grows, put the batch math (`can_run`, `run_batch`, output rolls) in `src/sim/machines/machine_batch.gd` (static).

## Step 3: tests. Commit message `M1-08: machine core tests`
**New file `tests/sim/test_machines.gd`.** Use a world from `content_with_machines` with a fixture machine `test_press`: 1×1, `recipe_group` `"test_press"`, `minutes` 5, `needs_operator` false, `input_crates` 2, `output_crates` 1. Give it a fixture recipe in the same group: 2 `rice` → 1 `rice_bran` + 1 `fish_scraps` at chance 0.5. If the helper can't add recipes, add `content_with(extra_by_file: Dictionary)`, which patches any data file, and use that.
1. `test_a_machine_registers_with_two_buffers`: place it; `MachineSystem.of(world).machine(id)` has an INPUT and an OUTPUT buffer at its origin with capacities 2 and 1 crates; `Inventory.holders_at` finds both.
2. `test_a_batch_takes_exactly_the_recipe_time`:
   - put 2 rice in the input
   - stepping 5 game minutes minus 1 tick makes nothing; one more tick makes exactly 1 batch
   - check `rice_bran` in the output and `batches == 1`
3. `test_no_input_means_no_progress`: an empty machine runs 60 minutes, and its status is `NO_INPUT` with `batches == 0`.
4. `test_a_full_output_stops_production_and_loses_nothing`:
   - fill the output to capacity with rice_bran, and put 20 rice in the input
   - run 60 minutes: `batches == 0`, status `OUTPUT_FULL`, and the units of rice plus rice_bran plus fish_scraps everywhere are unchanged
   - take the output's contents away and run 6 more minutes: production resumes (`batches >= 1`)
5. `test_chance_outputs_are_deterministic`:
   - two worlds with the same seed, 20 batches each: the same `fish_scraps` count
   - the count is strictly between 0 and 20 (it really rolls)
6. `test_removing_a_machine_drops_its_items_loose`: input and output items end up in loose piles at the origin, and the total is unchanged.
7. `test_save_and_load_mid_batch`: a save after 3 minutes; both worlds reach the same `state_hash()` 600 ticks later, with equal `batches`.
8. `test_fast_forward_matches_live_for_a_machine_without_an_operator`:
   - two worlds, 20 rice in the input and a large output (use a second fixture machine with `output_crates` 10)
   - one runs 60 minutes live, the other `fast_forward_step(30.0)` twice
   - the FF `batches` is less than or equal to the live count, and greater than or equal to the live count minus 1
9. `test_fillet_station_and_rice_mill_are_machines`: in a `NewGame` world, place each real machine on owned free land (find a free tile the way other placement tests do) and check that it registers. Its status is `NO_INPUT`, since nobody operates it yet.

Run `test_machines`, then the full suite, then `run_lint`.

## Rules
- Use typed GDScript and `##` docs. Keep files under 400 lines.
- No randomness except `world.rng(&"machines")`, and iterate in sorted id order.
- Don't touch `src/sim/staff/` in this packet.

## When you're done
- Pass criteria: the full suite passes completely, and `run_lint` passes.
- Write `docs/handoff/reports/P03a.md`.
