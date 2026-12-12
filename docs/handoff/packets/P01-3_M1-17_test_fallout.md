# P01-3 · M1-17 · Update the tests the dock changed, plus review fixes
Branch: `task/M1-17-dock-hatch` (continue it) · Follows P01-2 · Size: S–M

## State when you start
`DockSystem`, its states and its 11 tests are committed and green. The orchestrator has staged the deletion of `tests/sim/test_zz_scratch.gd`; your first commit includes it.

The full suite still has **13 non-view failures**. They are expected fallout from adding the dock and hatch. The 15 failures under `tests/view/` are the known missing-model ones: ignore them.

## Rule for this packet
**Keep each test's intent and update its expectation. Never weaken a test until it can't fail.** If a test pinned a number that the dock legitimately changes (coins, running costs, structure counts, error lists), recompute the new value from data and pin that, with a short comment saying why (`# +5 c/h: the export dock (M1-17)`). If you can't explain why a value changed, stop and report it. Don't guess.

## The failing tests and the cause of each
| Test | Cause | Fix |
|---|---|---|
| `tests/data/test_content_grid.gd`: `test_a_facade_must_link_an_interior_map`, `test_broken_maps_are_reported` | The `interior_map` error message changed ("…or an export dock…"). The extra dock start structure may also add one expected entry. | Update the expected messages and lists |
| `tests/data/test_content_numbers.gd`: `test_the_m1_subset_and_nothing_else` | `export_dock` and `import_hatch` are new M1 buildings | Add them to the expected set |
| `tests/integration/test_balance_run.gd`: two tests | The dock's running cost of 5 c/h, and one more start structure | Recompute the pinned values |
| `tests/integration/test_console.gd`: `test_driver_context_drives_the_sim_driver` | Probably a coins value pinned under the old running costs | Run it, read the assertion, recompute |
| `tests/sim/test_debug_commands.gd`: `test_advance_applies_queued_commands` | The same | The same |
| `tests/integration/test_economy_save.gd`: `test_pending_orders_and_the_ledger_round_trip` | Supplier `hatch` items now land in the hatch stock, not on the farm shelf | Assert on the hatch stock (`DockSystem.of(world).hatch_on(NewGame.SHACK).stock`), or buy a `farm` item (`feed_pellet`) if the test is about the farm shelf |
| `tests/sim/test_supplier.gd`: 4 tests | The same: the tests assumed no hatch exists | For "no hatch" tests, fill the hatch stock to capacity first so the fallback to farm storage is exercised. For delivery tests, assert on the hatch stock. Keep the "nothing lost" checks. |
| `tests/sim/test_interior_map.gd`: `test_the_import_hatch_site_is_reserved_in_the_back_wall` | The site is now occupied by the hatch, as intended | Change it to assert that the `import_hatch` structure sits at (2, 0) on the shack map, size 2 × 1 |

## Review fixes in `src/sim/logistics/dock_system.gd`
1. **Event `qty` must be what actually moved.** In both loops of `_step_dock`, sum the qty of the stacks returned by `take(...)`, and use that sum in the sent and arrived events instead of the planned `qty`. Add a test to `tests/sim/test_docks.gd`: `test_events_report_the_units_actually_moved`. Put a 3-unit stack in the inbox, and after the transfer both events have `qty == 3`.
2. **Comments:**
   - Replace `(R1)` in the two `_remove_*` doc comments with `(nothing is ever lost, GDD §14)`.
   - In `dock_state.gd` and `hatch_state.gd`, replace `([M1-17])` with `(M1-17)`. In Godot docs, square brackets make a class link.
3. **`data/buildings.json`:** the `export_dock` `_note` says "CONTENT gives no footprint", but CONTENT §5 does give 3 × 2. Change it to "3 x 2 (CONTENT 5)".
4. **`src/sim/economy/supply_target.gd`:** remove the doc comment's "**M1-17 plugs in here:**" sentence and say instead that the hatch is `DockSystem`'s `import_hatch` stock. This is a doc-comment-only change; touch no code.
5. **`docs/CONTENT.md` §5:** under the "Farm logistics pieces" table, add one line: `The import hatch's return chute holds 20 crates (placeholder, M1-17); returns travel at the linked dock's throughput.`

## Order
1. Commit the staged deletion: `M1-17: remove scratch test`.
2. Do the review fixes and their test. Run `run_tests` with filter `test_docks` until green. Commit.
3. Fix the failing tests one file at a time, with `run_tests` filtered to that file. Commit after each file.
4. Run the full suite with `run_tests` (no filter). Only the 15 `tests/view/` failures may remain.
5. Call `finish` with the report. List every pinned value you changed, its old and new value, and why.
