# P02c · M1-06 · Staff members, the Owner, assignment, walking and work
Branch: `task/M1-06-jobs-staff` (continue it) · Follows P02b · Size: L
Design: `docs/handoff/design/M1-06_jobs_staff.md` §4. Everything you need is restated here.

## Goal
Staff agents exist and do jobs from the board, on their own map:
- the Owner is created by the new-game setup
- assignment runs every few ticks
- paths come from the planner, within the per-tick cap
- agents walk at the data speed and count down the work time, faster with skill
- the work's effect comes from `JobWork`
- `daily_wages` feeds the economy

**Not in this packet:**
- job producers and hauling (P02d)
- map transfer, hiring and shifts (P02e)
- the view (P02f)

Write the tests first. Commit after each step.

## Don't read these files
These are already covered in this packet:
- `sim_world.gd`, `world_grid.gd`, `entity_store.gd`, `economy_system.gd`, `livestock_system.gd`
- `data/map.json` (72 KB: never read it whole; the exact edit strings are below)

You built `path_grid.gd`, `path_planner.gd`, `job.gd`, `job_board.gd`, `job_work.gd` and `staff_system.gd` in P02a and P02b. Read them when you need their exact names.

## Verified APIs
```gdscript
# world.entities: create(kind: StringName) -> int ; destroy(id) -> bool ; exists(id) -> bool
# world.tick: int ; GameClock.TICK_MINUTES == 0.12 ; GameClock.ticks_from_minutes(m: float) -> int
# world.content.balance().staff: StaffTuning (walk_tiles_per_min 1.33, path_requests_per_tick 20,
#     assign_interval_ticks 5, skill_speed_step 0.1, work_minutes {feed: 2, ...}, unreachable_retry_minutes 30)
# world.content.balance().wage_for(role: StringName, skill: int) -> int   # 0 for &"owner"; fish_handler 60, cook 80, +15%/skill
# EconomySystem.total_daily_wages(world) -> int   # sums daily_wages(world) of every system that has the method
# world.content.map_def(id: StringName) -> MapDef (null for test maps built by hand)
# ExactFloat.encode(f: float) -> String ; ExactFloat.decode(v: Variant, fallback := 0.0) -> float
# ItemStack.to_save_dict() / ItemStack.from_dict(d)
# world.map(id).structure(entity_id) -> PlacedStructure (null if gone); PlacedStructure.rect() -> Rect2i
# GridTestSupport.small_world(): map &"test" 16x16; x 0-1 shallow, 2-3 sand, rest land; rock (5,2); road y 7 x 4-7.
# LivestockTestSupport: world_with_tank(), TANK_A (2,3) 3x3, tank_id_at(world, TANK_A), stock_salmon(world, TANK_A)
```
**Tile space** (the M1-07 view contract): tile (x, y) covers x..x+1 and y..y+1, so an agent standing on a tile is at its centre, `Vector2(x, y) + Vector2(0.5, 0.5)`.

## Step 0: lint fixes from P02a. Commit message `M1-06: lint fixes (path grid)`
You now have a `run_lint` tool. It treats every GDScript warning as an error. On P02a's code it reported:
```
src/sim/staff/path_grid.gd:37: The local function parameter "map_id" is shadowing an already-declared variable at line 21 in the current class.
src/sim/staff/path_grid.gd:133: The variable "out" is declared below in the parent block.
tests/sim/test_path_grid.gd:71: The variable "snapped" has the same name as a built-in function.
```
Fix them by renaming:
- `build(world, p_map_id)`
- one `out` declared once, before the cache branch
- `snap_cell` in the test

Also, in `JobBoard.post`, delete the expired entries of `_cooldown` (tick <= now_tick) before checking the cooldown. Otherwise a long game's save grows forever. Add an assertion to `test_unreachable_cools_down_but_clicks_do_not`: after the post at tick 350, `to_dict()["cooldown"]` is empty.
Then run `run_lint` and fix every other problem it lists in `src/sim/staff/`, `src/core/content/defs/staff_*.gd` and the M1-06 tests. P02b's files were never linted, so expect some. The orchestrator's lint run found these:
- `job_board.gd`: about 10 locals and parameters named `job` shadow the method `job(id)`. Rename the locals to `j`, `entry` or `posted`, and **keep the method name `job(id)`**, because later packets call it.
- `job_board.gd:107`: `staff_id` is unused in `best_for`. Rename it `_staff_id`, keeping the parameter.
- `test_job_board.gd:46-47`: an `assert_eq` with an untyped Variant. Type the value first, for example `var d: Dictionary = ...`. Problems in other files (M1-17's are fixed on its own branch) go in your report only. Run `test_path_grid` and the P02b tests, then commit. From now on, run `run_lint` before every commit of `.gd` files. **It must pass before you finish.**

## Step 1: the staff entrance. Commit message `M1-06: MapDef.staff_entrance (where staff appear and leave)`
- **`src/core/content/defs/map_def.gd`:** add the field `## Tile where staff appear and leave (M1-06); start_focus when absent.` `var staff_entrance: Vector2i = Vector2i(-1, -1)`. Read it right after `start_focus`, with the same `int_list` pattern (field `"staff_entrance"`, not required). When it is missing, use `start_focus`.
- **`data/map.json`:** two edits, each unique in the file.
  - Replace `"start_focus": [64, 124]` with `"start_focus": [64, 124], "staff_entrance": [60, 131]`. That's the farm gate: the land tile between the supply crate (60–61, 130) and the road (y 132).
  - Replace `"start_focus": [8, 6]` with `"start_focus": [8, 6], "staff_entrance": [12, 10]`. That's the floor tile inside the front door.
- **Test:** in `tests/sim/test_new_game.gd`, add `test_maps_have_staff_entrances`:
  - the farm's `MapDef.staff_entrance` is (60, 131) and the shack's is (12, 10)
  - both are walkable in `PathGrid.build`

Commit.

## Step 2: StaffMember and the core loop. Commit message `M1-06: StaffMember and StaffSystem core (Owner, assignment, walking, work)`
**New file `src/sim/staff/staff_member.gd`,** `class_name StaffMember extends RefCounted`.
- **Constants:**
  - `const OWNER := &"owner"` and `const ENTITY_KIND := &"staff"`
  - states: `IDLE := &"idle"`, `WAITING_PATH := &"waiting_path"`, `WALKING := &"walking"`, `WORKING := &"working"`
  - P02e adds `TRANSFER` and `OFF_SHIFT`
- **Fields:**
  - `id: int`, `role: StringName`, `skill: int = 1`, `display_name: String`, `map_id: StringName`
  - `pos_prev: Vector2`, `pos_curr: Vector2`, `facing: Vector2`
  - `state: StringName = IDLE`, `job_id: int = 0`
  - `path: Array[Vector2i] = []`, `path_index: int = 0`
  - `work_left_min: float = 0.0`
  - `carry: Array[ItemStack] = []` (P02d)
  - `alert: bool = false`: the last job was unreachable; cleared when the next job starts
  - `look_seed: int = 0`
- **Functions:**
  - `func is_owner() -> bool`, which is `role == OWNER`
  - `func cell() -> Vector2i`, which is `Vector2i(floori(pos_curr.x), floori(pos_curr.y))`
  - `func place_at(c: Vector2i) -> void`, which sets both positions to the tile centre and clears the path
  - `func begin_tick() -> void`, which sets `pos_prev = pos_curr`
  - `func to_dict()` and `static func from_dict()`. Write the positions, `facing` and `work_left_min` with `ExactFloat.encode`, write `carry` with `to_save_dict`, and write the path as `[[x, y], ...]`.

**Changes to `src/sim/staff/staff_system.gd`:**
```gdscript
var _members: Dictionary[int, StaffMember] = {}

## Adds a staff member (an entity of kind StaffMember.ENTITY_KIND) standing on `cell` of `map_id`.
func add_member(world: SimWorld, role: StringName, skill: int, display_name: String,
        map_id: StringName, cell: Vector2i) -> StaffMember
## Creates the Owner at the staff entrance of the first outdoor map (sorted map ids), or of the first map.
## Does nothing if an Owner exists. Called by NewGame.create_world.
func add_owner(world: SimWorld) -> StaffMember
func owner() -> StaffMember                       # null if none
func member(id: int) -> StaffMember
func members() -> Array[StaffMember]               # by ascending id
## The staff entrance of `map_id`: MapDef.staff_entrance when the map has a def, otherwise the
## first walkable tile in row-major order (hand-built test maps). (-1, -1) if none.
func entrance(world: SimWorld, map_id: StringName) -> Vector2i
## Wages per day: the sum of balance.wage_for(role, skill) over every member (the Owner draws 0).
func daily_wages(world: SimWorld) -> int
```
- **`NewGame.create_world`** (`src/sim/world/new_game.gd`): after the map loop and before `world.events.begin_tick(...)`, add:
  ```gdscript
  var staff: StaffSystem = StaffSystem.of(world)
  if staff != null:
      staff.add_owner(world)
  ```
  The Owner starts as `"Owner"`, skill 5, on the farm at (60, 131).
- **`tick(world, dt_min)`:** do the steps in this exact order.
  1. `planner.apply_events(world)`
  2. `planner.serve(world, tuning.path_requests_per_tick)`
  3. For each member, by ascending id: `m.begin_tick()`, then by state:
     - `WAITING_PATH`: `var r := planner.take_result(m.id)`. If it is null and the member is not queued, re-request (this happens after a load); if it is null and queued, keep waiting. If `r.ok`, set `m.path = r.cells`, `m.path_index = 1` (cells[0] is the start), and the state to `WALKING`. If the path has only 1 cell, go straight to `_arrive`. Otherwise call `_unreachable(world, m)`.
     - `WALKING`: `_walk(world, m, tuning.walk_tiles_per_min * dt_min)`.
     - `WORKING`: `m.work_left_min -= dt_min`. When it reaches `<= 0.0`, call `_finish(world, m)`.
  4. If `world.tick % tuning.assign_interval_ticks == 0`: for each `IDLE` member, by id, call `_assign(world, m)`.
- **`_assign(world, m)`:**
  - `job := board.best_for(m.id, m.role, m.is_owner(), m.map_id, m.cell())`. If it is null, return.
  - If `job.map_id != m.map_id`, return without reserving it; P02e adds the walk to the door. Write a one-line comment that says so.
  - Otherwise:
    - reserve it, set `m.job_id = job.id` and `m.alert = false`
    - `goals := JobWork.goals(world, job, planner.grid(world, m.map_id), m.cell())`
    - if `goals` is empty, call `_unreachable`
    - otherwise call `planner.request(m.id, m.map_id, m.cell(), goals)` and set the state to `WAITING_PATH`
    - push `&"job_started"` (entity = job id, data `{"staff": m.id, "kind": String(job.kind)}`)
- **`_walk(world, m, budget)`:**
  - Before taking each step to the next path cell, check that the cell is still walkable (`planner.grid(...).is_walkable`). If it isn't, re-request a path to the same job's goals and set the state to `WAITING_PATH`.
  - Move toward the cell's centre:
    - if `dist <= budget`: snap to it, `budget -= dist`, `path_index += 1`
    - otherwise move `budget` along the direction, and stop
  - Set `m.facing` to the direction of the last step.
  - When `path_index == path.size()`, call `_arrive`.
- **`_arrive(world, m)`:**
  - set the state to `WORKING` and `m.work_left_min = JobWork.work_minutes(world, job, tuning) / (1.0 + tuning.skill_speed_step * (m.skill - 1))`
  - `facing` becomes the direction from the agent to the job target's rect centre, if the job has a target structure
- **`_finish(world, m)`:**
  - `var reason := JobWork.finish(world, job, m)`
  - if the reason is "", push `&"job_done"`; otherwise push `&"job_failed"` with data `{"staff", "kind", "reason"}`
  - `board.complete(job.id)`, `m.job_id = 0`, and the state becomes `IDLE`
- **`_unreachable(world, m)`:**
  - `board.mark_unreachable(job.id, world.tick, GameClock.ticks_from_minutes(tuning.unreachable_retry_minutes))`
  - push `&"job_unreachable"` (entity = job id, data `{"staff": m.id, "kind": ...}`)
  - `m.alert = true`, `m.job_id = 0`, and the state becomes `IDLE`
- **Edge case:** if a member's job is missing from the board (for example, it was completed by a load mismatch), set the member to `IDLE`.
- **`fast_forward`:** still only `apply_events`. Agents stay where they are; P02e adds the aggregate.
- **Save:** add `"members": [m.to_dict() ...]` by id. `load_state` rebuilds `_members`.
- **`tuning`:** read `world.content.balance().staff` each tick. Don't cache it across ticks.

**Additions to `src/sim/staff/job_work.gd`:**
```gdscript
## Where to stand for `job`: around its target structure (grid.work_tiles of the structure's rect) when
## job.target_id names a structure on job.map_id; else the job cell itself if walkable; else
## grid.work_tiles(Rect2i(job.cell, Vector2i.ONE), from).
static func goals(world: SimWorld, job: Job, grid: PathGrid, from: Vector2i) -> Array[Vector2i]
## The base work time in game minutes: tuning.work_minutes.get(job.kind, 1.0). (P02d refines plant/harvest
## per tile and haul per pickup and drop.)
static func work_minutes(world: SimWorld, job: Job, tuning: StaffTuning) -> float
## Does the job's effect now. Returns "" on success or the reason it failed: command_for(job), then
## validate() and apply(); haul returns "Hauling comes in P02d" for now.
static func finish(world: SimWorld, job: Job, m: StaffMember) -> String
```

**Existing test to update:** `tests/sim/test_new_game.gd:61`. The entity count is now `structures + 1` (the Owner). Change the expectation and its message ("one entity per structure, plus the Owner").

**New test `tests/sim/test_staff_core.gd`.** These tests use `GridTestSupport.small_world()` and add staff with `add_member`, unless stated otherwise. Post jobs straight onto `StaffSystem.of(world).board` with `Job.make(...)`, and use cells on land (x ≥ 4) so goals are the cell itself.
1. `test_new_game_has_the_owner_at_the_farm_gate`: with `NewGame.create_world(2)`, `owner()` is not null, its role is `&"owner"`, its map is the farm, its `cell()` is (60, 131) and `daily_wages` is 0.
2. `test_the_owner_does_clicked_jobs_first`:
   - put the Owner at (8, 8)
   - post an auto feed job at (9, 8) first, then an owner_only feed job at (14, 14) with another target_id
   - step until the first `job_started` event: its entity is the clicked job's id
3. `test_two_staff_never_take_the_same_job`:
   - two fish handlers at (8, 8) and one feed job: after 10 ticks exactly one member has that `job_id`
   - post a second job, and after 10 more ticks the two job_ids differ and are both non-zero
4. `test_unreachable_jobs_are_skipped_and_flagged`:
   - one porter at (8, 8); post a haul job at (0, 5), which is shallow with shallow all around
   - within 10 ticks: a `job_unreachable` event, `alert == true`, the state is idle and the board is empty
   - then post a haul job at (10, 10): it starts and `alert` becomes false
5. `test_path_requests_stay_under_the_cap`:
   - 30 porters at (4, 8), and 30 haul jobs at cells (4..13, 10..12)
   - for 40 ticks, after each step, `planner.served_last_tick <= 20`
   - it equals 20 at least once
   - by the end, all 30 members have left `WAITING_PATH`
6. `test_walking_speed_matches_the_data`:
   - one porter at (4, 10) and a haul job at (12, 10), 8 tiles east
   - count the ticks the member spends in `WALKING`. The expected count is `ceili(8.0 / (1.33 * 0.12))` (that's 51); compute it that way in the test and allow ±1
7. `test_skill_makes_work_faster`:
   - a fish handler at skill 1 and another at skill 5, each with a feed job on its own cell (path of 1 cell)
   - ticks in `WORKING`: `ceili(2.0 / 0.12)` for skill 1 and `ceili(2.0 / 1.4 / 0.12)` for skill 5, ±1 each
8. `test_a_clicked_feed_job_feeds_the_tank`:
   - `LivestockTestSupport.world_with_tank()`, `stock_salmon`, then set `feed = 0.0`
   - add the Owner at (8, 8) with `add_member(world, &"owner", 5, "Owner", MAP, Vector2i(8, 8))`
   - run `QueueOwnerJobCommand.new(MAP, Job.FEED, tank, TANK_A)` through `GridTestSupport.run`
   - step up to 600 ticks until `job_done`. Then the tank's feed is > 0 and the board is empty
9. `test_daily_wages_feed_the_economy`: a fish handler at skill 1 (60) plus a cook at skill 2 (`wage_for(&"cook", 2)`). `daily_wages` and `EconomySystem.total_daily_wages(world)` both equal the sum.

**Add to `tests/integration/test_staff_save.gd`:**
- `test_save_mid_walk_keeps_the_agent_on_track`: a porter walking a long haul. Save and load after 20 ticks, then step both worlds 60 ticks: the `state_hash()` values are equal, and so are the member's `to_dict()` values.

Run the tests, then the whole suite. Commit.

## Rules
- **Doc comments describe what the code does now.** At the end, rewrite `StaffSystem`'s class doc comment: what it owns, the tick order, and the events it pushes. Drop the P02b roadmap list, which named things that aren't planned. Refer to classes as `[JobBoard]`, not `[class JobBoard]` (project style). Fix that in every `src/sim/staff/` file.
- Use typed GDScript and `##` docs everywhere. Keep each file under 400 lines. If `staff_system.gd` grows past about 350 lines, move the per-state handlers into `src/sim/staff/staff_movement.gd` (`class_name StaffMovement`, static functions).
- Don't use the global random functions; nothing here is random. Iterate members by id.
- Don't reach into other systems' internals. Use only the APIs above and your own P02a/P02b classes.

## When you're done
- Pass criteria:
  - the new tests pass
  - the full suite shows only the known view failures plus anything the orchestrator listed
  - any NEW failure in a test of another system is reported with its message and left alone. Don't weaken anything
- Write `docs/handoff/reports/P02c.md`.
