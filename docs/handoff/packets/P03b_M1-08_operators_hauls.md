# P03b · M1-08 · Operators, feed hauls and the adjacent pull
Branch: `task/M1-08-machines` (continue it) · Follows P03a · Size: M
Design: `docs/handoff/design/M1-08_machines.md` §3 and §4. It is binding; read both, plus §2 for the status rule.

## Goal
Machines that need an operator run when the Owner works them. Inputs arrive from loose crates next to the machine and from porter hauls, and the outputs are hauled away to storage. The card's acceptance tests pass.

Write the tests first. Commit after each step.

## Verified facts
- **P03a built:** `MachineSystem` (`src/sim/machines/`) with `machine(id)`, `machines_on(map)` (check the actual name), `pick_recipe`, `can_run`, `run_batch`, the status constants and `_operator_working()`, which returns false for now. Read `machine_system.gd` first.
- **Staff (M1-06):**
  - `Job.OPERATE` exists, with role `processor`. `JobBoard.best_for` lets the Owner do every role.
  - `JobProducers.scan` (`src/sim/staff/job_producers.gd`) posts the world's jobs with `_post(...)`, by map and in sorted order.
  - `JobWork` has `command_for`, `check`, `goals`, `work_minutes`, `finish`, and the haul legs with `_haul`, `_buffer_at` and `_store_of`.
  - `StaffSystem.of(world).board.jobs()`, `member(id)`; `StaffMember.state`, `StaffMember.WORKING`.
- **`balance.staff.job_priority`** lives in BOTH `data/balance.json` and `tests/fixtures/content_min/balance.json`.
- **Test worlds:**
  - `CropTestSupport.world()` is a small world with storage and staff. See how `tests/sim/test_job_producers.gd` builds its worlds and adds the Owner (`add_member(world, &"owner", 5, "Owner", MAP, cell)`) or a porter.
  - `GridTestSupport.run(world, PlaceStructureCommand.new(map, &"fillet_station", cell))` places a machine. Check that the def ids are placeable in that world (unlock `start`, owned land).

## Step 0: review fixes from P03a. Commit message `M1-08: batch quality from the consumed inputs; status order (review fix)`
1. **`MachineSystem.run_batch` computes grade and freshness from the WRONG stacks.**
   - It takes the inputs with `m.input.take(...)` and then reads `m.input.stacks`, which hold what is LEFT. When the input is emptied, the outputs come out at top grade and 100 freshness.
   - Fix: collect the stacks that `Inventory.take(world, m.input, item, qty)` returns, and compute the lowest grade and lowest freshness from those.
   - Use `Inventory.take` (not `m.input.take`) and `Inventory.put(world, m.output, stack)` (not `m.output.add`), so the stock events fire like everywhere else. `can_run` already guarantees the room.
   - Test `test_outputs_inherit_the_consumed_inputs_quality`: put 2 rice of grade 1, freshness 60 in the `test_press`. After the batch, the `rice_bran` is grade 1 with freshness 60 ±0.5 (it decays a little during the 5 minutes; allow that), not grade 3 with freshness 100.
2. **`MachineSystem._status` doesn't follow design §2's order for operator machines.** It returns `NO_STAFF` whenever no operator is working, even with no input or a full output. Rewrite it to the design order for both kinds:
   1. WORKING: an operator machine whose operator is working (`_operator_working`), or a machine without an operator that has `progress_min > 0` and can run
   2. OUTPUT_FULL: some recipe has its inputs, but none can run
   3. NO_INPUT: no recipe has its inputs
   4. NO_STAFF: an operator machine that can run and has an open, unreserved operate job (`_operate_job_open`, step 1)
   5. IDLE: otherwise
3. **`test_fillet_station_and_rice_mill_are_machines`** accepts `NO_STAFF or NO_INPUT`. An empty machine must be exactly `NO_INPUT`, so assert that.

## Step 1: operate jobs. Commit message `M1-08: operate jobs (the Owner works the machines)`
- **Data:** `"operate": 45` in `staff.job_priority` in both balance files. Extend the CONTENT §1 job-priority row if it lists the kinds.
- **`JobWork`** (design §3):
  - `check` for OPERATE returns `MachineSystem.of(world).can_run_now(world, job.target_id)`, a new public function: `""`, or `"No machine"` / `"No input"` / `"Output full"`.
  - `work_minutes` for OPERATE is the machine def's `minutes`.
  - `finish` for OPERATE calls `MachineSystem.of(world).operate(world, job.target_id)`, which checks `can_run_now` again, then runs one batch of `pick_recipe` and returns `""` or the reason.
  - `goals` stays the default (the work tiles around the target structure).
- **`JobProducers._scan_machines(world, board, tuning, map_id)`:** called from `_scan_map` after the plots. For each machine on the map, by id, that has `needs_operator` and whose `can_run_now` is `""`, post `Job.OPERATE` with target the machine id and cell its origin. Count it toward the cap.
- **`MachineSystem._operator_working(world, m)`:** true when the board has an OPERATE job with `target_id == m.id` reserved by a member whose state is `WORKING`. Also add `_operate_job_open(world, m)`, true for an unreserved OPERATE job, and use it for the `NO_STAFF` status (design §2 rule 4). `MachineSystem` may read `StaffSystem.of(world)`, but it must handle null (worlds without staff).

## Step 2: inputs. Commit message `M1-08: feed hauls into machines and the adjacent loose pull`
- **Adjacent pull** (design §4), in `MachineSystem.tick`:
  - every `world.content.balance().staff.scan_interval_ticks` ticks (`world.tick % n == 0`)
  - per machine by id, the ring around its rect, by row then column
  - from a loose pile there, move items any recipe of its group uses, up to `Inventory.room`, with `Inventory.take` and `Inventory.put`
- **Feed hauls** (design §4), in `_scan_machines`:
  - **When:** for the machine's first recipe by id, for each input item where `m.input.units(item) < 2 * qty`
  - **Source:** the nearest buffer on the map with that item and role STORE, OUTPUT or LOOSE, not closed and not owned by this machine. Nearest means Manhattan from the machine origin, then the lowest owner id.
  - **The job:** `Job.HAUL` with `target_id` = the source owner (0 for loose) and cell = the source cell, payload `{"item", "role", "to": [origin.x, origin.y], "to_owner": machine id, "to_role": "input"}`
- **`JobWork._haul`,** leg 1: rename `_store_of` to `_target_buffer(world, map_id, owner_id, role)` and pass the role from `payload.get("to_role", "store")`. Leg 0 already accepts STORE sources through `_buffer_at`; check that it does and fix it if not.
- **The generic haul scan stays as it is,** so STORE is never a generic source.

## Step 3: acceptance tests. Commit message `M1-08: operator and haul tests (card acceptance)`
**Add to `tests/sim/test_machines.gd`,** or a new `tests/sim/test_machine_staff.gd` if that file nears 400 lines:
1. `test_the_owner_operates_the_fillet_station`:
   - a small world with the Owner, a `fillet_station` placed, and 1 salmon put straight into its input
   - run until a `machine_batch_done` event, at most 60 game minutes
   - the output holds 12 `salmon_portion` and 2 `fish_scraps` (roe is a chance)
   - the time from the Owner's first `WORKING` tick on that job to the batch is 10 game minutes ±1 tick, with the skill factor: compute the expected value from the Owner's skill and `skill_speed_step` and assert against it
2. `test_an_operator_machine_never_runs_without_staff`:
   - the same setup, but no members
   - after 120 minutes: `batches == 0` and status `NO_STAFF`
3. `test_buffer_limits_hold`:
   - a fillet station with `input_crates` 4 (the default), and 100 salmon loose on a tile next to it
   - after the pull: the input holds at most 4 crates' worth (`Inventory.room` is 0), and the rest stays loose
   - total salmon is unchanged
4. `test_a_full_output_stops_the_operator_and_loses_nothing`:
   - fill the fillet station's output to capacity and put salmon in its input; add the Owner and NO storage, so nothing can haul the output away
   - after 120 minutes: `batches == 0`, status `OUTPUT_FULL`, no OPERATE job on the board, and the total units of salmon and portions are unchanged
5. `test_porters_feed_the_machine_and_haul_its_output_to_storage`:
   - a `storage_shelf` holding 3 salmon, a fillet station 6 tiles away, the Owner and a porter
   - run 4 game hours: the shelf ends up with `salmon_portion` > 0 and the station has run 3 batches
   - salmon + portions/12 is conserved: count salmon as 1 and each 12 portions as 1 batch done, the simplest form being `batches + remaining salmon == 3`
6. `test_rice_mill_runs_a_batch`: 10 `paddy_rice` in the mill's input and the Owner. After one batch, the output holds 8 `rice` and 2 `rice_bran`.

**Fallout:** run the whole suite. Tests that now break because the Owner operates something keep their assertions and get `auto_jobs = false` with the M1-06 comment, as in P02d. List them in the report.

## Step 4: scenario. Commit message `M1-08: machines scenario for the screenshots`
`scenarios/machines.json`, copying the shape of `scenarios/livestock.json`:
- seed 808, time "09:00"
- place a `fillet_station` at a free owned farm tile near the gate (60, 131), for example (64, 128), and a `rice_mill` next to it, for example (67, 127). Check that both placements validate: the scenario test fails on errors.
- `debug_spawn_items` at the fillet station origin with salmon 3, and at the mill origin with paddy_rice 30. `machine_at` registers them, so the items go into the inputs.
- a second `fillet_station`, for example (64, 131), whose output is filled: spawn 60 `salmon_portion` at its origin. If spawning only fills the input, find another way, such as a debug command, and describe it in the report.
- `advance_minutes` 15
- camera presets `default` (farm, focus between the machines, size 12) and `wide` (size 22)
- `_note`: "M1-08: fillet station and rice mill working, one fillet station with a full output; for the screenshots."

## Rules
- Use typed GDScript and `##` docs. Keep every file under 400 lines.
- Use no randomness, and keep everything in sorted order.
- Nothing is lost: every move goes through `Inventory`, and failures drop loose.

## When you're done
- Pass criteria: the full suite passes completely, and `run_lint` passes.
- Write `docs/handoff/reports/P03b.md`.
