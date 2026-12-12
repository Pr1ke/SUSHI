# P03b-2 · M1-08 · Review fixes for P03b
Branch: `task/M1-08-machines` (continue it) · Follows P03b · Size: S
Design: `docs/handoff/design/M1-08_machines.md` §2–§4. Read `docs/handoff/reports/P03b.md` for what P03b did.

## Goal
Fix what the orchestrator's review found. The full suite must pass at the end: 692/692 or more, with no failure left over.

Commit after each step.

## Step 1: split `machine_system.gd` (464 lines; the limit is about 400). Commit message `M1-08: split MachineSystem (status and staff helpers)`
- Move these into a new static helper file `src/sim/machines/machine_rules.gd` (`class_name MachineRules`):
  - `_status`, `_operator_working`, `_operate_job_open` and `_pull_adjacent`
  - the new output-room helper from step 2
- Each becomes a `static func` taking `(system: MachineSystem, world, m, ...)`. `MachineSystem` calls them.
- No behaviour change in this step. The tests must pass as before: 691/692, the same one failure.

## Step 2: output room for the whole batch. Commit message `M1-08: can_run checks room for every output together`
- **The bug:** `can_run` checks `m.output.room_for(item)` for each output on its own. A batch with 3 outputs (fillet: portions, scraps, roe) can pass three separate checks and still overfill the 4 crates together. `run_batch` then uses `m.output.add`, which has no checks, so the buffer goes over capacity.
- **Fix:** `MachineRules.output_fits(world, m, r) -> bool`:
  - Take the units each item will have after the batch: the current units plus every output's full qty (chance outputs count at full qty). Items not in the recipe keep their current units.
  - Sum `ceil(units / crate_units)` over all items (`ItemBuffer._crates` is static; make it public as `crates_for(n, crate_units)` if you need it).
  - True when the sum is ≤ `m.output.capacity`, or when the capacity is ≤ 0 (unlimited).
- `can_run` returns `"Output full"` when `output_fits` is false.
- **Test** in `tests/sim/test_machines.gd`, on a fixture machine without an operator whose recipe has 3 outputs (extend `GridTestSupport.content_with_machines`, or reuse the fillet recipe on a no-operator test def):
  - an output holding 1 crate of each output item, sized so that every per-item check passes but the sum would need more than 4 crates
  - `can_run` returns `"Output full"`, and after 30 minutes no batch has run

## Step 3: status order. Commit message `M1-08: machine status follows the design order`
- **Rewrite the status rule exactly as design §2 orders it:**
  1. `WORKING`: an operator machine whose operate job is reserved by a member in `WORKING`, or a machine without an operator with `progress_min > 0` that can run
  2. `OUTPUT_FULL`: some recipe has its inputs, but none can run
  3. `NO_INPUT`: no recipe has its inputs
  4. `NO_STAFF`: an operator machine that can run, with an open operate job that nobody has reserved
  5. `IDLE`: anything else, such as an operator on the way, or the job not yet posted
- **What changes:**
  - A runnable operator machine with an unreserved operate job is `NO_STAFF`, not `IDLE`.
  - An empty machine is always `NO_INPUT`, never `NO_STAFF`.
  - A machine without an operator that can't run while `progress_min > 0` is `OUTPUT_FULL` (rule 2), not `WORKING`.
- **Tests:**
  - **`test_an_operator_machine_never_runs_without_staff`** (`tests/sim/test_machine_staff.gd`): with salmon in and nobody on the map, it asserts `NO_STAFF` after 120 minutes (the producers posted the operate job and nobody reserved it; `CropTestSupport.world()` has no Owner unless a test adds one), plus `batches == 0` and an operate job on the board.
  - An empty operator machine is `NO_INPUT` (test_machines test 9 already asserts this; keep it).

## Step 4: feed hauls from storage, and test 6 of test_job_producers. Commit message `M1-08: storage feeds machines; kitchen haul test counts storage hauls only`
- **`JobProducers._feed_source`:** allow STORE buffers again, as design §4 says.
  - STORE → machine INPUT is the main feed path: fish harvested into a shelf feed the fillet station, and the import hatch feeds the kitchen stations (M1-11).
  - It can't ping-pong, because INPUT buffers are never haul sources.
  - Fix the doc comment.
- **`tests/sim/test_job_producers.gd::test_kitchen_hauls_never_target_the_import_hatch` fails because of P03b, not before it:**
  - The shack's kitchen stations are now machines.
  - The rice pile at (6, 8) gets a feed haul into the rice cooker (`to_role: "input"`), and that is correct.
  - **Change the test:** look only at storage hauls, the HAUL jobs whose payload has no `to_role` or `to_role == "store"`. Assert that the storage haul targets the fridge and never the hatch. With the fridge full, no *storage* haul is posted.
  - Add one assertion that a feed haul for the rice cooker exists and that its `to_owner` is the rice cooker's id.
  - Don't change what the test protects: **storage hauls never target the import hatch.**
- **Run `test_machine_staff`, `test_job_producers`, every staff test and the view tests.** If allowing STORE breaks another test, read why.
  - A test that assumed a storage keeps its items while a machine on the same map wants them is now wrong: fix the test, and explain it in the report.
  - A real bug, such as an endless loop, a carry loss or an item count that changes: fix the code.

## Step 5: the operate priority. Commit message `M1-08: operate job priority 45 in data`
- **`src/core/content/defs/staff_tuning.gd`:** add `&"operate"` to `PRIORITY_KEYS`, after `&"harvest_plot"`.
- **`data/balance.json` and `tests/fixtures/content_min/balance.json`:** `"operate": 45` in `staff.job_priority`.
- **The test of the staff tuning** in `tests/data/` (grep `job_priority`) reads 45 for operate.

## Check and commit
- Full suite: every test passes, none left over. Then `run_lint`. `machine_system.gd` must be under 400 lines.
- Write `docs/handoff/reports/P03b-2.md` with the final test count.
