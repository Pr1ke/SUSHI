# P01 · M1-17 · Export dock and import hatch (sim only)
Branch: `task/M1-17-dock-hatch` · Card: `docs/tasks/M1_vertical_slice.md`, section "M1-17" · Size: M
Needs: P00 merged (so the tools run on Linux).

## Goal
The farm has a pre-built **export dock** linked to the shack. Each interior map has a fixed **import hatch**. A new `DockSystem` moves crates from the dock to the hatch at the data throughput, and returns from the hatch's return chute to the dock's return bay. Nothing is ever lost. Save, load and determinism hold. The supplier (M1-12) now delivers hatch items into the real hatch.

The view and screenshots are **not** part of this packet. They come in P01b.

## Read (only these)
- `docs/handoff/CHEATSHEET.md`
- `src/sim/items/storage_system.gd`, whole. **This is your template**: how it registers structures from `structure_placed` and `structure_removed` events, the `_sync` first scan, `_ensure`, `_remove` (it closes the buffer and drops its stacks as loose crates), and `save_state` / `load_state`.
- `src/sim/items/item_holder_system.gd`, whole (40 lines).
- `src/sim/items/item_buffer.gd`: lines 1–75 (fields, `create`) and the signatures of `room_for`, `take`, `add`, `units`, `stacks_to_save` and `stacks_from_save`.
- `src/core/content/defs/building_def.gd`, whole (the kinds list and the storage and capacity validation around line 76).
- `src/core/content/map_content_checks.gd`: lines 60–85 (the `interior_map` rule).
- `tests/integration/test_storage_save.gd` (the save round-trip pattern) and `tests/sim/test_supplier.gd` (you will update it).
- **Never read `data/map.json` whole.** It is 72 KB of terrain rows. Run `grep` for `start_structures` and `"def":` to find the lines, then change them with `edit_file`.

## Decisions already made (binding)
1. **Two new building kinds**, `export_dock` and `import_hatch`. Add them to `BuildingDef.KINDS` with doc lines. The `storage` (climate) and `capacity` (crates) fields become required for these two kinds as well as for `storage`. Add two fields:
   - `throughput_per_min: float`: required for `export_dock`, > 0. Crates per game minute.
   - `return_capacity: int`: required for both new kinds, ≥ 1. Crates.
2. **`data/buildings.json` gets two entries.** Copy the style of the `door` and `fridge` entries, with a `_note` citing CONTENT §5.
   - `export_dock`: category `farm`, size [3, 2], kind `export_dock`, storage `cold`, capacity 30, `throughput_per_min` 4, `return_capacity` 20, cost 3000, running_cost_per_hour 5, unlock `start`.
   - `import_hatch`: category `restaurant`, size [2, 1], kind `import_hatch`, `"terrain": ["wall"]`, `"fixed": true`, storage `cold`, capacity 20, `return_capacity` 20, unlock `start`. No cost: like `door`, it is not for sale. Its `return_capacity` of 20 is a placeholder because CONTENT gives none. Say so in the `_note`.
3. **`data/map.json` start structures:**
   - Farm: add `{"def": "export_dock", "at": [85, 151], "interior_map": "shack", "_note": "CONTENT 13: the pre-built export dock beside the shack facade, linked to the shack (M1-17)."}`. The tiles x 85–87, y 151–152 are owned land and free. If placement fails, move it one tile at a time east along y 151 and report it.
   - Shack: add `{"def": "import_hatch", "at": [2, 0], "_note": "M1-17: fixed in the back wall, zone import_hatch."}`.
4. **The link reuses `PlacedStructure.interior_map_id`.** It is already saved and already passed through by `Placement.build`.
   - Relax the `map_content_checks.gd` rule so that `interior_map` is allowed on kinds `restaurant` **and** `export_dock`. Keep the check that the target is an interior map.
   - A dock with an empty link (player-built) links to the first map in `world.map_ids()` order that has an import hatch. A link command is out of scope; say so in the notes.
5. **The buffers**, created with `ItemBuffer.create(role, map, origin, structure_id, climate, capacity)`:

   | Owner | Buffer | Role | Climate | Capacity | Found by tile? |
   |---|---|---|---|---|---|
   | Dock | `inbox` | `INPUT` (porters put, nobody takes) | `cold` | 30 | yes |
   | Dock | `return_bay` | `OUTPUT` (porters take compost) | `ambient` | 20 | yes |
   | Hatch | `stock` | **`STORE`** | `cold` | 20 | yes |
   | Hatch | `returns` | `INPUT` | `ambient` | 20 | **no** |

   - `item_buffers(dock_id)` returns `[inbox, return_bay]`, and `item_buffers(hatch_id)` returns `[stock]` only.
   - `all_item_buffers()` returns **all four** of every dock and hatch, in a stable order (sorted by structure id, then the order above), so `StorageSystem` ages them all.
   - **Why the hatch stock is `STORE` and not `OUTPUT`**, as the M1-05 card note suggested: `SupplyTarget._add_if_room` only delivers to buffers where `can_put()` holds. An `OUTPUT` hatch would make the supplier skip it. And why `returns` is hidden from tile lookups: `SupplyTarget.buffers` takes every non-loose buffer at the hatch origin, so a visible `returns` buffer would receive supplier groceries once `stock` is full.
6. **The transfer rule**, per linked dock, per tick (and per fast-forward step with its `dt_min`):
   ```
   acc += throughput_per_min * dt_min
   moved = false
   while acc >= 1.0:
       pick the FIRST stack in inbox.stacks whose item has hatch.stock.room_for(item, crate_units) > 0
       if none: break
       qty = min(crate_units, that room); taken = inbox.take(item, qty)   # owner-side calls
       for s in taken: hatch.stock.add(s)                                 # freshness and grade carry over
       acc -= 1.0; moved = true; push crate_sent and crate_arrived
   if not moved: acc = minf(acc, 1.0)      # no banking: an idle dock never bursts later
   ```
   - The returns work the same way: `hatch.returns` → `dock.return_bay`, with their own `return_acc` and the same throughput. Events `return_sent` and `return_arrived`.
   - When several docks link to one hatch, process them in ascending dock id.
   - "Chilled on the way" needs no code. The crate moves within one tick, and both ends are `cold` buffers that `StorageSystem` ages.
7. **Events** (constants on `DockSystem`):
   - `crate_sent`: entity = dock, data `{map, x, y, to_map, item, qty}`
   - `crate_arrived`: entity = hatch, data `{map, x, y, from_map, item, qty}`
   - `return_sent` and `return_arrived`: the same shape, in the reverse direction
8. **Removal.**
   - A removed dock closes its buffers and drops both buffers' stacks as loose crates at its origin, through `Inventory.drop_loose`, exactly like `StorageSystem._remove`.
   - The hatch is `fixed` and can't be removed. If its structure vanishes anyway (map rebuilt), drop its stacks the same way.
   - A dock whose linked map has no hatch simply doesn't transfer. That's not an error. It pushes nothing, since alerts come later.
9. **The queries the next tasks need.** Each gets a `##` doc comment.
   - `static func of(world) -> DockSystem`
   - `docks() -> Array[DockState]`, ordered by id
   - `dock(id) -> DockState`
   - `hatch_on(map_id) -> HatchState`
   - `hatch_returns(world, map_id) -> ItemBuffer`: for M1-11's waste bin, which puts into it with `Inventory.put`
   - `sent_total() -> int` and `returned_total() -> int`
10. **The state classes** (`extends RefCounted`, `to_dict()` and `static from_dict()`):
    - `DockState { id, map_id, origin, link, inbox, return_bay, acc, return_acc, sent, returned }`
    - `HatchState { id, map_id, origin, stock, returns }`
    - Save `acc` and `return_acc` with `ExactFloat.encode`, and stacks with `stacks_to_save()`.
    - `load_state({})` must work: old saves have no `docks` key, and the first `_sync` then registers the structures.
11. **Files:** `src/sim/logistics/dock_system.gd` (`class_name DockSystem extends ItemHolderSystem`, id `&"docks"`, order `TickOrder.LOGISTICS`), `dock_state.gd` and `hatch_state.gd`. Keep each under 400 lines. Split the transfer into `dock_transfer.gd` (static functions) if needed.
12. **CONTENT:** under the "Farm logistics pieces" table in `docs/CONTENT.md` §5, add one line: `The import hatch's return chute holds 20 crates (placeholder, M1-17); returns travel at the linked dock's throughput.`

## Tests to write first
`tests/sim/test_docks.gd`:
- `test_new_game_has_a_dock_linked_to_the_shack_and_a_hatch`: one `export_dock` on the farm with link `shack`, and one `import_hatch` on the shack at (2, 0).
- `test_throughput_matches_data_within_one_percent`:
  - every tick, top the inbox up to full (`Inventory.put` of `rice`) and empty `hatch.stock` (`take`)
  - over 500 ticks (60 game minutes), crates moved = 240 ± 2.4
- `test_full_hatch_backs_up_and_loses_nothing`: fill `stock` to 20 crates and put 10 crates in the inbox. After 200 ticks, the inbox still has 10 crates, `stock` has 20, and the units of every item are conserved (`Inventory.total_units`).
- `test_idle_dock_does_not_bank_a_burst`: 1000 ticks empty, then 10 crates in the inbox. After 1 tick, at most 1 crate has moved.
- `test_returns_reach_the_farm_return_bay`: 5 crates of compost in `hatch_returns`, then 50 ticks. All of them are in `return_bay`. With the bay full, they wait in `returns`.
- `test_transfer_keeps_grade_and_freshness`
- `test_supplier_delivers_hatch_items_into_the_hatch_stock_never_returns`
- `test_removing_the_dock_drops_its_crates_as_loose`
- `test_fast_forward_moves_no_more_than_live`: one 30-minute fast-forward step with plenty of stock moves ≤ 120 crates.

`tests/integration/test_docks_save.gd`:
- `test_save_load_mid_transfer_keeps_every_crate`: run an odd number of ticks so `acc` is fractional, then save and load. The `state_hash` is equal. After 300 more ticks, both worlds have equal hashes and equal unit totals.
- `test_determinism_two_runs`

## Existing tests that will probably need updating
Change only what the dock and hatch legitimately change, and list each change in the report.
- `tests/sim/test_supplier.gd`: hatch-fallback tests assumed that no hatch exists. Keep their intent:
  - for "no hatch", remove the hatch structure directly in the test with `world.map(NewGame.SHACK).remove_structure(id)`, then step once
  - or fill the hatch first
- Running costs: the dock adds 5 c/h, so an unattended day now costs 120 c more. Look for pinned daily totals (M1-12 notes say `empty` loses 192 c a day) in `tests/sim/test_economy.gd`, `tests/integration/test_balance_run.gd` and `test_scenarios.gd`.
- Start structure counts and entity ids in `tests/sim/test_new_game.gd` and in the scenario tests.

## Don't touch
`src/core/` contracts (`SimSystem`, `SimCommand`, `SimWorld`), `SupplyTarget` and `SupplierSystem` (no change is needed: decision 5), everything under `src/view/`, and other task cards.

## Done when
- [ ] Every test above exists and passes. `tools/test.ps1` is green and `tools/lint.ps1` is clean.
- [ ] `grep -rn "randf\|randi\|Time\.\|OS\." src/sim/logistics` prints nothing.
- [ ] The card is set to `Status: in-progress · Branch: task/M1-17-dock-hatch`. Leave "Notes for next agent" to the orchestrator: put your draft in `docs/handoff/reports/P01.md`.
