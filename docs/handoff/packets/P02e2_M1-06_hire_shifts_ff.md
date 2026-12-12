# P02e2 · M1-06 · Hiring, shifts and fast-forward for staff
Branch: `task/M1-06-jobs-staff` (continue it) · Follows P02e · Size: M
Design: `docs/handoff/design/M1-06_jobs_staff.md` §7 and §8. Everything you need is restated here.

## Goal
1. `HireStaffCommand` hires from the fixed M1 candidate list.
2. Staff work their shift hours, walk to the staff entrance afterwards and vanish until the next shift.
3. Staff do work during fast-forward too: never more than live play would.

Write the tests first. Commit after each step.

## Decisions (binding)
- **Hiring.**
  - `HireStaffCommand.new(candidate_index: int)`, with `type_id()` = `&"hire_staff"`.
  - Validation reasons: `"No such candidate"`, `"%s is already on the team" % name`, and `"The %s map doesn't exist" % map`.
  - Apply: `add_member(world, c.role, c.skill, c.display_name, c.map, entrance(world, c.map))`. Record the index in `StaffSystem._hired: Array[int]`, which is saved. Push `&"staff_hired"` (entity = the member id, data `{"role", "map"}`).
  - Hiring costs nothing up front. Wages are daily (M1-12 already charges `daily_wages`).
- **Shifts.** Shifts are `[start, end)` in minutes of the day. The Owner has no shift and is always on.
  - Members on an **outdoor** map use `tuning.farm_shift` (06:00–18:00).
  - Members on an **interior** map work from the first opening minute minus `restaurant_shift_margin_minutes` to the last closing minute plus the margin. Use `balance.opening_hours: Array[TimeWindow]`: the minimum `start_minute` and the maximum `end_minute`, which gives 10:00–23:00 today.
  - Store them as `StaffMember.shift_start` and `shift_end`, set when the member is added.
- **Off shift.**
  - An off-shift member that is `IDLE` walks to `entrance(world, map)` and then becomes `OFF_SHIFT` (new state), hidden from `members_on`.
  - A member who is mid-job when the shift ends finishes the job first.
  - When the shift starts, an `OFF_SHIFT` member reappears at the entrance as `IDLE`.
  - `StaffMember.is_on_shift(minute_of_day: int) -> bool`.
- **Fast-forward** (`StaffSystem.fast_forward(world, dt_min)`, called with 30-minute steps):
  1. `planner.apply_events(world)`, then `JobProducers.scan(...)` once if `auto_jobs`.
  2. For each member by id that is on shift at the step's start minute and on its home map: drop its current job (release it, clear the path, `leg = 0`; carried items go down loose at its tile through the existing `_drop_carry`, so the next scan hauls them), then take jobs in a loop:
     - `budget = dt_min * world.content.balance().livestock.ff_efficiency` minutes
     - `job = board.best_for(...)`, skipping jobs on other maps
     - `cost = manhattan(m.cell(), job.cell) / tuning.walk_tiles_per_min + JobWork.work_minutes(...) / skill factor`. For a haul, add the leg-2 walk too.
     - stop if `cost > budget`, if `ff_jobs_per_step` jobs are done, or if no job is left
     - otherwise reserve it, do it with `JobWork.finish` (for a haul, both legs in a row), complete it, `budget -= cost`, and `place_at` the job's first goal tile
  3. Off-shift handling as in the live tick: a member that is off shift at the step's start goes straight to `OFF_SHIFT` at its entrance, and comes back on when the shift starts.
  4. Members in `TRANSFER` finish the transfer straight away.

  FF is conservative by design: the budget is only `ff_efficiency` of the time, and there are no partial jobs.

## Verified APIs
```gdscript
# world.clock.minute_of_day_whole() -> int (0..1439) ; world.content.balance().opening_hours: Array[TimeWindow]
#   TimeWindow: start_minute, end_minute (ints)
# world.content.balance().staff.hire_candidates: Array[StaffCandidateDef] (display_name, role, skill, map)
# world.content.balance().livestock.ff_efficiency (0.85) ; world.fast_forward_step(30.0)
# DebugSetTimeCommand exists for tests that need a time of day: grep "class_name DebugSetTimeCommand" for its _init.
```

## Step 1: hiring. Commit message `M1-06: HireStaffCommand (fixed M1 candidates)`
- **New file:** `src/sim/staff/hire_staff_command.gd`.
- **Test** `tests/sim/test_hire_staff.gd` (`NewGame.create_world(9)`, step once):
  - hiring candidate 0 (Mika, fish_handler, farm) adds a member at the farm entrance (60, 131) with role `fish_handler` and skill 1
  - hiring 0 again is rejected with `"Mika is already on the team"`
  - index 99 is rejected with `"No such candidate"`
  - hiring candidate 3 (Aiko, cook, shack) puts her at (12, 10) on the shack
  - `daily_wages` = 60 + `wage_for(&"cook", 2)`
  - the command round-trips through its args

Commit.

## Step 2: shifts. Commit message `M1-06: shifts (farm 06:00-18:00, restaurant opening hours with a margin)`
**Test** `tests/sim/test_staff_shifts.gd`:
1. `test_farm_staff_leave_after_their_shift_and_return`:
   - hire Mika, then set the time to 17:50 with the debug command
   - run to 18:30: she walked to (60, 131), is `OFF_SHIFT` and is absent from `members_on(&"farm")`
   - run to 06:10 the next day: she is `IDLE` or busy, and present again
2. `test_restaurant_shift_follows_opening_hours`: Aiko's `shift_start` is 600 (10:00) and her `shift_end` is 1380 (23:00).
3. `test_the_owner_has_no_shift`: at 03:00 the Owner is still present.
4. `test_a_job_in_progress_is_finished_before_leaving`:
   - give Mika a long job just before 18:00, using a `harvest_tank` work time of 10 minutes
   - she finishes it (`job_done`) before going off shift

Commit.

## Step 3: fast-forward. Commit message `M1-06: staff fast-forward (aggregate, never more than live)`
**Test** `tests/integration/test_staff_fast_forward.gd`:
1. `test_ff_does_no_more_work_than_live`:
   - two identical worlds, each with a stocked tank, 200 loose pellets and one hired fish handler on its own map, as in P02d's 3-day test
   - run one game day live in world A and with `fast_forward_step(30.0)` × 48 in world B
   - count the feed jobs done (`job_done` with kind feed in A; in B, count `StaffSystem.ff_jobs_done`, a new saved counter, plus its events)
   - B ≤ A, and B ≥ 1
   - the tank in B is fed (`condition_report.fed`) at the end
2. `test_ff_respects_shifts`: a fast-forward from 19:00 to 05:00 does no farm jobs.
3. `test_ff_mid_job_loses_nothing`:
   - a porter carrying a crate mid-haul, then one `fast_forward_step`
   - the rice total (buffers + carry) is unchanged

Run the tests, then the whole suite. Commit.

## Rules
- Use typed GDScript and `##` docs. Keep each file under 400 lines: put the shift logic and the FF loop in their own files (`staff_shifts.gd`, `staff_fast_forward.gd`, static helpers) if `staff_system.gd` is near the limit.
- Use no randomness, and keep everything in sorted order.

## When you're done
- Pass criteria: the full suite passes completely, and `run_lint` passes.
- Write `docs/handoff/reports/P02e2.md`.
