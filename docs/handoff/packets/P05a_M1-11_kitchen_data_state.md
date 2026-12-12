# P05a · M1-11 · Kitchen data, state, shari hold, waste bin, demand and sold out
Branch: `task/M1-11-kitchen`. The orchestrator creates it from main after M1-10 merges. Size: M–L.
Design: `docs/handoff/design/M1-11_kitchen.md`. It is binding. Read all of it; this packet is §2, §3, §5 (hold), §7 and §8, plus the demand of §4.

## Goal
The ground the stations and servers (P05b, P05c) stand on:
- the data
- the state classes with save
- the 3-hour shari hold
- compost leaving machines and the kitchen through the waste bin
- line demand
- sold-out dishes

There are no new jobs yet. Write the tests first. Commit after each step.

## Verified facts
- **Content:**
  - `MachineDef` (`src/core/content/defs/machine_def.gd`): `recipe_group`, `minutes`, `needs_operator`, `input_crates`, `output_crates`, `read(r)`
  - `BalanceDef` sections: `SECTIONS` and `read_section`. `CustomerTuning` (M1-10) is the newest tuning-class pattern. The fixture `tests/fixtures/content_min/balance.json` needs every section.
  - `data/dishes.json` has salmon_nigiri, kappa_maki and tamago_nigiri. Tests that list dishes: `tests/data/test_content_numbers.gd` (lines ~42 and ~147) and `tests/data/test_content_db.gd` (~136).
- **Items:**
  - `Freshness.loss_per_minute(content, item, climate)` (`src/sim/items/freshness.gd`, line ~43) returns 0 for `decay == "none"`
  - `ItemDef.hold_hours` (shari: 3) is read but unused
  - `Freshness.decay_buffer` turns stacks at 0 into `balance.spoiled_item` (compost) and pushes `items_spoiled` (`{map, x, y, item, qty, into}`, entity = the buffer owner)
- **Storage:** `StorageSystem` (`src/sim/items/storage_system.gd`) tracks buildings of kind `storage` (`STORAGE_KIND`, `is_storage`), with `BuildingDef.capacity` and `storage` climate. The waste bin is `{"id": "waste_bin", "kind": "waste", ...}` with no capacity.
- **Hatch:** `DockSystem.of(world).hatch_returns(world, map_id) -> ItemBuffer` (role INPUT: others may `Inventory.put` into it).
- **The generic haul's target:** `JobProducers._target_of(world, source)` (`src/sim/staff/job_producers.gd` ~line 240), the nearest STORE with room, never the hatch.
- **Machines:** `MachineSystem.of(world)`, `machines_on(map_id)`, `machine(id)`; `MachineState.input`/`output` (ItemBuffers at the origin); `world.content.recipes_in_group(group)`.
- **Restaurant (M1-10):**
  - `RestaurantState` (`src/sim/restaurant/restaurant_state.gd`): `tickets` (open, oldest first), `menu`, `sold_out`, `stats`; `to_dict`/`from_dict`
  - `Ticket` (`src/sim/restaurant/customers/ticket.gd`): `id`, `dish`, `group`, `member`, `tick`
  - `RestaurantSystem.tick` runs `CustomerFlow.step` per restaurant
- **Staff:** `StaffMember` (`src/sim/staff/staff_member.gd`): `carry: Array[ItemStack]`, `to_dict`/`from_dict`. Roles: owner, fish_handler, farmer, porter, cook, server, dishwasher (`balance.wages`).
- **Scan cadence:** `balance.staff.scan_interval_ticks` (25). The pattern for "every N ticks" is `world.tick % interval == 0`.

## Step 1: data. Commit message `M1-11: kitchen data (tuning, operator role and minutes, tamago out)`
- **`data/dishes.json`:** remove `tamago_nigiri`, as design §2 explains. Fix the tests that list dishes. Leave CONTENT §7's row (it says K1).
- **`MachineDef`:**
  - `operator_role: StringName`, optional, default `&"processor"`, one of the staff roles plus processor
  - `operator_minutes: float`, optional, default = `minutes`; it must be > 0 and ≤ `minutes`, else an error
- **`data/machines.json`:** `rice_cooker`, `nigiri_station` and `maki_station` get `"operator_role": "cook"`; `rice_cooker` also gets `"operator_minutes": 2`.
- **`KitchenTuning`** (`src/core/content/defs/kitchen_tuning.gd`), read from the new balance section `kitchen`, with every key of design §2 and the values given there. Add it to `BalanceDef` (`kitchen`), `SECTIONS`, `data/balance.json` and the content_min fixture.
- **CONTENT §5:** the "Kitchen numbers (M1-11)" table.
- **Tests** (`tests/data/`): the new fields and their errors; the kitchen section is read.

## Step 2: state. Commit message `M1-11: plate, pass and kitchen state`
- **`src/sim/restaurant/kitchen/plate.gd`** (`class_name Plate`, RefCounted): the fields of design §3 plus `age_min: float` (minutes on the pass, design §9: `world.tick` doesn't move inside the restaurant's FF sub-steps, so the pass counts minutes itself), with `to_dict`/`from_dict`.
- **`RestaurantState`** gains:
  - `pass_plates: Array[Plate]`, `clean_plates: int`, `dirty_at_seats: Dictionary` (seating structure id → int; save the keys as strings), `dirty_at_wash: int`
  - `ticket_minutes: Array[float]` (cap 200, newest last), `wasted: Dictionary` (`plates`, `shari` and `other` → int), `alerts: Array[StringName]`
  - All of it is saved. Old dicts load as empty, and `clean_plates` loads as `start_clean_plates` when missing.
  - `RestaurantSystem.create` sets `clean_plates` from the tuning.
- **`Ticket.taken: bool`** (saved, default false).
- **`StaffMember.plate: Plate`** (null = none), saved as a dict or null.
- **Tests:** round trips of Plate, of a RestaurantState with the kitchen fields, and of a StaffMember holding a plate; old dicts load.

## Step 3: shari hold and compost. Commit message `M1-11: shari hold, compost out of machines, waste bin to the hatch`
- **The hold:** `Freshness.loss_per_minute` returns `100 / (hold_hours × 60)` for items with `hold_hours > 0` and decay `none`, in every climate except the freezer (design §5). Shari then spoils into compost after 3 hours through the existing path.
- **Wasted shari:** `RestaurantSystem.tick` **and** `fast_forward` count (each event once; in FF all of the step's events are in the list together, and `RestaurantSystem._read_structure_events` shows how to read each one once) the `items_spoiled` events whose `map` is a restaurant's and whose `item` is an item with `hold_hours > 0` into `r.wasted["shari"]`. Other spoiled items on a restaurant map go to `r.wasted["other"]`.
- **Compost leaves machines:** each tick, `MachineSystem` moves every `spoiled_item` stack out of a machine's input and output to a loose pile at its origin (`Inventory.drop_loose`).
- **The waste bin:** `StorageSystem` also tracks kind `waste`. The buffer is a STORE with capacity `kitchen.waste_bin_crates`, ambient climate and filters `[spoiled_item]`. Keep the change small: `is_storage` accepts both kinds, and the capacity and filters come from the kind.
- **Filtered storage first:** in `JobProducers._target_of`, rank the candidate STOREs whose `filters` contain the item before the others (then distance, then owner id). Loose compost then goes to the waste bin, not the fridge. It's a general rule, so check the existing haul tests still pass.
- **Bin to chute:** every `scan_interval_ticks`, move whole compost crates from each restaurant's waste bin buffer into `DockSystem.hatch_returns(world, map)` while the returns have room (`Inventory.take` then `Inventory.put`; put back what doesn't fit). Do it from `RestaurantSystem` or a small `KitchenWaste` static helper that it calls.
- **Tests:**
  - shari at 100 is at about 50 after 90 minutes and compost after 3 h 1 min, in the fridge (cold) too; `wasted.shari` counts it
  - compost in a machine's input lands loose at its origin
  - a loose compost pile in the shack gets a storage haul to the waste bin, not the fridge
  - a waste bin holding 2 crates of compost is empty after a scan, and the hatch returns hold them

## Step 4: demand and sold out. Commit message `M1-11: line demand and sold-out dishes`
- **`src/sim/restaurant/kitchen/kitchen_demand.gd`** (`class_name KitchenDemand`, static):
  - `of(r) -> Dictionary` (dish → int) = open tickets not `taken`, minus plates on the pass with `ticket == 0`, per dish, never below 0. P05b subtracts the plates in progress.
  - `sold_out(world, r) -> Array[StringName]`, sorted: a menu dish is sold out when some ingredient isn't available on the map. Available means units > 0 in any buffer of the map (`Inventory.buffers_on`), or a machine on the map has a recipe making that item whose inputs all have units > 0 on the map (one level).
- **`RestaurantSystem`** updates `r.sold_out` every `scan_interval_ticks`, and pushes `dish_sold_out` / `dish_back` (`{map, dish}`) on changes.
- **Tests:**
  - demand with 3 salmon_nigiri tickets, 1 taken, and 1 matching plate on the pass is 1
  - with no cucumber on the shack map, kappa_maki is sold out; adding cucumber brings it back (with the events)
  - shari counts as available when the rice cooker's recipe inputs (rice and vinegar) are on the map

## Check and commit
- **Perf canary:** `tests/integration/test_livestock_save.gd` times 24 game days of catch-up against 2000 ms. Main measures about 1300 ms. Anything you add to the restaurant tick or FF sub-steps counts, so keep it cheap: no per-call scans of the event list, and no per-minute rebuilding of data that only changes with content or structures.
- Full suite, then `run_lint`. Everything must pass. Files stay under 400 lines, with tabs.
- Write `docs/handoff/reports/P05a.md`.
