# P02g · M1-06 · The acceptance sweep
Branch: `task/M1-06-jobs-staff` (continue it) · Follows P02f · Size: S–M

## Goal
Prove the whole staff system holds together. Check the card's acceptance list against the tests, add the whole-system tests below, and leave the branch green and lint-clean.

## Step 1: the card's list, mapped to tests
Confirm that each of these exists, passes, and asserts what it says. Fix any that only check that "something happened".

| Card acceptance item | Test |
|---|---|
| The Owner does clicked jobs first | `test_staff_core.gd::test_the_owner_does_clicked_jobs_first` |
| Two staff never take the same job | `test_staff_core.gd::test_two_staff_never_take_the_same_job` |
| Unreachable jobs are skipped and flagged | `test_staff_core.gd::test_unreachable_jobs_are_skipped_and_flagged` |
| A hired fish handler alone keeps a tank fed for 3 days | `test_job_producers.gd::test_a_hired_fish_handler_alone_keeps_a_tank_fed_for_3_days` |
| Path requests stay under the per-tick cap | `test_staff_core.gd::test_path_requests_stay_under_the_cap` |
| The Owner crosses from the farm to the shack for a clicked job and comes back | `test_owner_crossing.gd::test_the_owner_crosses_to_the_shack_for_a_clicked_job_and_comes_back` |

## Step 2: whole-system tests. Commit message `M1-06: whole-system staff tests (determinism, save anywhere, busy farm)`
**New test `tests/integration/test_staff_world.gd`:**
1. `test_a_busy_day_is_deterministic`:
   - two `NewGame.create_world(21)` worlds with the same commands: the `staff` scenario's setup (sea intake, stock 10 salmon, 80 loose pellets, hire candidates 0, 1 and 2), a field planted with rice, and one `QueueOwnerJobCommand`
   - run one game day: the `state_hash()` values are equal
2. `test_save_and_load_at_awkward_moments_stays_in_step`:
   - the same world as test 1
   - for each of the ticks 37, 250, 1111 and 4000, take a fresh copy, save and load at that tick, run both copies to tick 6000, and compare hashes
   - at those ticks someone is mid-walk, mid-work or carrying. Assert at least one of those states at tick 250, so the test really covers it
3. `test_nothing_is_lost_on_a_busy_farm`:
   - the same world, for one game day
   - sample every 250 ticks: the units of every item, in buffers plus carried by staff, never fall, except feed eaten and items spoiled
   - simpler alternative: track `rice` only, which no system consumes in M1, and assert that it never decreases except through harvest increases
4. `test_staff_counts_stay_sane_under_load`:
   - hire all 6 candidates and add 24 more porters with `add_member`
   - post 100 haul jobs from loose piles spread over the owned farm plots
   - run 2000 ticks: `served_last_tick <= 20` every tick, no job is reserved by two members, and every job is done, failed or unreachable

Run the tests and the whole suite.

## Step 3: final checks. Commit message `M1-06: acceptance sweep`
- **Purity guard.** P02e left a debug `FileAccess.open("res://out/...")` write in `StaffSystem`, and `tests/integration/test_sim_purity.gd` did not catch it. Add a BANNED entry `["file access (sim state is plain data)", "\\b(FileAccess|DirAccess)\\b"]`, with two ALLOWED entries for the loaders that need it: `["file access (sim state is plain data)", "res://src/core/content/"]` and `["file access (sim state is plain data)", "res://src/core/scenario/"]`. Grep `src/sim` and `src/core` for `FileAccess` and `DirAccess` first; if any other file uses them legitimately, allow its prefix and say why in the report. Add a case to `test_scanner_ignores_comments_and_strings`, or a new small test, that shows `FileAccess.open(` is caught in code.
- `run_lint` passes.
- The full suite passes completely, and `run_lint` passes.
- Every class, every public function and every command `_init` in `src/sim/staff/` has a `##` doc comment. `QueueOwnerJobCommand._init` has none yet. Class references use `[ClassName]` style.
- Every new file is under 400 lines. List the line counts of `src/sim/staff/*.gd` in your report.
- In the report, write a "Notes for next agent" draft for the M1-06 card (the orchestrator edits the card):
  - the classes and their roles
  - the data in `balance.staff`
  - how other systems post jobs: M1-08 `operate`, and M1-11 `cook`, `serve`, `clear` and `wash`. Add a kind to `Job.ROLE_FOR`, give it a priority and work time in data, a goal rule in `JobWork.goals`, and an effect in `JobWork.finish`
  - `auto_jobs`
  - the view source
  - the known simplifications (feeding without a shelf walk, no transfer in FF, one outdoor map)

Commit, then finish with the report `docs/handoff/reports/P02g.md`.
