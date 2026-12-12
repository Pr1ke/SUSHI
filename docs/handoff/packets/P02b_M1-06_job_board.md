# P02b · M1-06 · Jobs, the job board, and the Owner's clicked jobs
Branch: `task/M1-06-jobs-staff` (continue it) · Follows P02a · Size: M
Design: `docs/handoff/design/M1-06_jobs_staff.md` §3. Everything you need is restated here, so don't open it.

## Goal
- the job data and a `JobBoard` that dedupes, reserves, picks the best job and saves
- a skeleton `StaffSystem` that owns the board and P02a's `PathPlanner`
- `JobWork.command_for(job)`, which maps a job to the instant command that does its effect
- `QueueOwnerJobCommand`, the player's click

**No staff members yet**: P02c adds them.

Write the tests first, and commit after each step with the message shown.

## Don't read these files
Everything you need from them is in this packet:
- `sim_world.gd`, `world_grid.gd`, `livestock_system.gd`, `crop_system.gd`
- the instant command files (`feed_tank_command.gd` and the rest)
- `data/map.json`

Read a file only if a test fails and the error names it.

## Verified APIs
```gdscript
# SimCommand (src/core/sim_command.gd): override type_id() -> StringName, validate(world) -> String ("" = ok),
#   apply(world) -> void, args_to_dict() -> Dictionary, args_from_dict(args: Dictionary) -> void.
#   _init must work with no arguments. Found automatically (no list to edit).
# The instant commands (validate() gives the player-facing reason; apply() does the effect):
FeedTankCommand.new(map_id: StringName, tank_id: int, amount: int = 0)          # "The tank is empty", "The feed hopper is full", "No feed_pellet in storage ..."
HarvestTankCommand.new(map_id: StringName, tank_id: int, min_kg: float = 0.0)
PlantCropCommand.new(map_id: StringName, cell: Vector2i, crop: StringName, area: Rect2i = Rect2i())
HarvestPlotCommand.new(map_id: StringName, cell: Vector2i)
WaterPlotCommand.new(map_id: StringName, cell: Vector2i)
FloodPaddyCommand.new(map_id: StringName, cell: Vector2i)
# SimSystem: system_id(), order(), tick(world, dt_min), fast_forward(world, dt_min), save_state() -> Dictionary,
#   load_state(data: Dictionary). Found automatically by class_name. Pattern for the accessor:
#   static func of(world: SimWorld) -> StaffSystem: return world.system(ID) as StaffSystem
# TickOrder.JOBS == 1000.  world.tick: int (the tick counter).  world.content.balance().staff: StaffTuning (P02a)
# StaffTuning.job_priority: Dictionary[StringName, int] (keys clicked, feed, harvest_tank, harvest_plot, water, flood, haul)
# StaffTuning.unreachable_retry_minutes: float.  GameClock.ticks_from_minutes(minutes: float) -> int
# world.events.push(type: StringName, entity: int = 0, data: Dictionary = {})
# DataRead.as_int / as_float / as_bool / as_string / as_string_name / as_dict / as_array (value, fallback)
# Test helpers (tests/support/livestock_test_support.gd):
#   LivestockTestSupport.world_with_tank() -> SimWorld   # 16x16 map &"test", round tank A at (2,3) (3x3), sea intake
#   LivestockTestSupport.tank_id_at(world, LivestockTestSupport.TANK_A) -> int
#   LivestockTestSupport.stock_salmon(world, LivestockTestSupport.TANK_A) -> TankState   # stocks 20 salmon, FILLS the hopper
#   LivestockSystem.of(world).tank(id) -> TankState ; TankState.feed: float (hopper units)
#   GridTestSupport.run(world, cmd) -> String          # one real tick; "" when applied
```

## Step 0: review fix from P02a. Commit message `M1-06: work_tiles uses the 4-neighbour tiles (review fix)`
`PathGrid.work_tiles` must return only the tiles **4-adjacent** to the rect: directly above, below, left or right of a footprint tile, and outside it. No corners, because staff stand face-on to what they work on. P02a's packet had a wrong tie order in its expected list, and the fix is to correct the list, not to change the rule.
- In `src/sim/staff/path_grid.gd`, replace the `rect.grow(1)` ring with the 4-neighbours of each footprint cell. Skip cells inside the rect and duplicates, and keep the sort. Update its doc comment.
- In `tests/sim/test_path_grid.gd`, `test_work_tiles_ring_a_shelf` expects exactly 6 tiles: `[Vector2i(6, 4), Vector2i(5, 3), Vector2i(5, 5), Vector2i(4, 3), Vector2i(3, 4), Vector2i(4, 5)]`. The distances from (8, 4) are 2, 4, 4, 5, 5, 5, with ties broken by y, then x.
- Run `test_path_grid`, then commit.

## Step 1: Job and JobBoard. Commit message `M1-06: Job and JobBoard (dedupe, reservation, best job, save)`
**New file `src/sim/staff/job.gd`,** `class_name Job extends RefCounted`.
- **Kinds and their roles:**
  ```gdscript
  const FEED := &"feed"; const HARVEST_TANK := &"harvest_tank"; const PLANT := &"plant"
  const HARVEST_PLOT := &"harvest_plot"; const WATER := &"water"; const FLOOD := &"flood"; const HAUL := &"haul"
  const OPERATE := &"operate"; const COOK := &"cook"; const SERVE := &"serve"; const CLEAR := &"clear"; const WASH := &"wash"
  ## The role each kind needs. The Owner counts as every role.
  const ROLE_FOR: Dictionary[StringName, StringName] = {
      &"feed": &"fish_handler", &"harvest_tank": &"fish_handler",
      &"plant": &"farmer", &"harvest_plot": &"farmer", &"water": &"farmer", &"flood": &"farmer",
      &"haul": &"porter", &"operate": &"processor", &"cook": &"cook",
      &"serve": &"server", &"clear": &"server", &"wash": &"dishwasher"}
  ## The kinds the player can click in M1 (each maps to an instant command; see JobWork).
  const CLICKABLE: Array[StringName] = [&"feed", &"harvest_tank", &"plant", &"harvest_plot", &"water", &"flood"]
  ```
  `const` typed dictionaries may not parse in Godot 4.7. If they don't, make them `static var` with the same values, and note that in your report.
- **Fields:**
  - `id: int`, `kind: StringName`, `map_id: StringName`
  - `target_id: int` (tank id for tank kinds, 0 for plot kinds)
  - `cell: Vector2i` (the plot tile clicked, or the target's origin)
  - `role: StringName`, `priority: int`, `owner_only: bool`
  - `reserved_by: int` (0 = free), `created_tick: int`
  - `payload: Dictionary` with JSON-safe values only (a plant job has `{"crop": "rice"}`, a haul job comes in P02d)
- **Functions:**
  - `static func make(kind, map_id, target_id, cell, tuning: StaffTuning, owner_only := false, payload := {}) -> Job`
    - role = `ROLE_FOR.get(kind, &"")`
    - priority = `tuning.job_priority[&"clicked"]` when owner_only, else `tuning.job_priority.get(kind, 0)`
  - `func key() -> String`, the dedupe key: `"%s|%s|%d|%d,%d|%s" % [kind, map_id, target_id, cell.x, cell.y, payload.get("item", "")]`
  - `to_dict()` / `static from_dict()`, with the cell as `[x, y]`

**New file `src/sim/staff/job_board.gd`,** `class_name JobBoard extends RefCounted`:
```gdscript
var _jobs: Dictionary[int, Job] = {}
var _next_id: int = 1
var _cooldown: Dictionary[String, int] = {}     # key -> first tick it may be posted again

func post(job: Job, now_tick: int) -> int
    # 1. an open job with the same key exists:
    #    - if job.owner_only and the existing one is not reserved: promote it (owner_only = true,
    #      priority = job.priority) and return its id
    #    - otherwise return its id unchanged (nothing new is posted)
    # 2. not owner_only and _cooldown[key] > now_tick: return 0 (cooling down after "unreachable")
    # 3. else: job.id = _next_id; _next_id += 1; job.created_tick = now_tick; store; return job.id
func job(id: int) -> Job                         # null when gone
func jobs() -> Array[Job]                        # every job, by ascending id
func size() -> int
func reserve(id: int, staff_id: int) -> bool     # false if missing or already reserved
func release(id: int) -> void                    # reserved_by = 0
func complete(id: int) -> void                   # removes the job
func mark_unreachable(id: int, now_tick: int, retry_ticks: int) -> void   # removes it; _cooldown[key] = now_tick + retry_ticks
func has_open_clicked() -> bool                  # any unreserved owner_only job
func best_for(staff_id: int, role: StringName, is_owner: bool, map_id: StringName, from: Vector2i) -> Job
    # Owner, if has_open_clicked(): the unreserved owner_only job with the LOWEST id, on ANY map (click order).
    # Otherwise, among unreserved jobs on map_id that are not owner_only, and (is_owner, or job.role == role,
    # or job.role is empty): the highest priority, then the smallest Manhattan distance |from - job.cell|,
    # then the lowest id. null if none.
func to_dict() -> Dictionary      # {"next_id", "jobs": [...by id], "cooldown": {key: tick}}
static func from_dict(data: Dictionary) -> JobBoard
```

**New test `tests/sim/test_job_board.gd`.** It builds jobs with `Job.make(...)` and a tuning from `ContentDB.shared().balance().staff`; no world is needed.
1. `test_post_dedupes_by_key`: ids are 1, then 2. The same key again returns the first id, and the size doesn't change. A different cell gives a new id.
2. `test_a_job_is_reserved_by_one_staff_member`: `reserve(id, 7)` gives true and `reserve(id, 8)` gives false. After `release`, `reserve(id, 8)` gives true.
3. `test_best_for_orders_by_priority_then_distance_then_id`: on map `&"farm"`, from (0, 0), post three jobs:
   - haul at (1, 0), priority 30
   - feed at (9, 9), priority 60
   - feed at (5, 5), priority 60

   The Owner gets the feed at (5, 5). A porter gets the haul. A farmer gets null. Reserve the (5, 5) feed: the Owner now gets (9, 9).
4. `test_staff_never_get_clicked_jobs_and_the_owner_takes_them_in_click_order`:
   - post an auto feed job, then clicked jobs A (map `&"shack"`) and B (map `&"farm"`)
   - the Owner on the farm gets A, the lowest clicked id, even though it is on another map
   - a fish handler gets the auto feed job
   - reserve A and B: the Owner now gets the auto feed job
5. `test_unreachable_cools_down_but_clicks_do_not`:
   - mark an auto job unreachable at tick 100 with retry 250. Reposting the same key at tick 200 gives 0; at tick 350 it gives a new id
   - an owner_only job with the same key posts at tick 200
6. `test_a_click_promotes_an_open_auto_job`: post an auto feed job, then a clicked one with the same key. The id is the same, `owner_only` is true, and the priority is 100.
7. `test_board_round_trip`: post 3 jobs, reserve one, mark one unreachable, then do `from_dict(to_dict())`. `to_dict()` is equal, and the next post gets the same id on both boards.

Run the tests. Commit.

## Step 2: StaffSystem skeleton and JobWork. Commit message `M1-06: StaffSystem skeleton (board, planner, save) and JobWork.command_for`
**New file `src/sim/staff/staff_system.gd`,** `class_name StaffSystem extends SimSystem`.
- `const ID := &"staff"`, `order()` returns `TickOrder.JOBS`, and `static func of(world)`.
- `var board: JobBoard = JobBoard.new()` and `var planner: PathPlanner = PathPlanner.new()`.
- `tick(world, _dt)` and `fast_forward(world, _dt)` call `planner.apply_events(world)` and nothing more yet (P02c fills them in).
- `save_state()` returns `{"board": board.to_dict(), "planner": planner.to_dict()}`, and `load_state` reads it back.
- The class doc comment lists what P02c to P02e add, so the next packet knows where things go.

**New file `src/sim/staff/job_work.gd`,** `class_name JobWork extends RefCounted`, with static functions only:
```gdscript
## The instant command that does [param job]'s effect, or null for kinds without one (haul, and the M1-08/M1-11 kinds).
static func command_for(job: Job) -> SimCommand
    # feed -> FeedTankCommand.new(job.map_id, job.target_id)
    # harvest_tank -> HarvestTankCommand.new(job.map_id, job.target_id, 0.0)
    # plant -> PlantCropCommand.new(job.map_id, job.cell, DataRead.as_string_name(job.payload.get("crop")))
    # harvest_plot -> HarvestPlotCommand.new(job.map_id, job.cell)
    # water -> WaterPlotCommand.new(job.map_id, job.cell)
    # flood -> FloodPaddyCommand.new(job.map_id, job.cell)
## Why the job can't be done now ("" when it can): the instant command's validate(), or
## "Nothing to do for <kind>" when command_for is null and the kind is not haul.
static func check(world: SimWorld, job: Job) -> String
```

**New test `tests/integration/test_staff_save.gd`:**
- `test_a_world_with_jobs_saves_and_loads`: use `NewGame.create_world(4)` and post two jobs straight onto `StaffSystem.of(world).board`. Save and load the world the way `tests/integration/test_docks_save.gd` does; read only its first 40 lines for the pattern. Then:
  - the loaded board's `to_dict()` equals the original's
  - stepping both worlds 10 ticks gives equal `state_hash()`

Run the tests. Commit.

## Step 3: QueueOwnerJobCommand. Commit message `M1-06: QueueOwnerJobCommand (clicked jobs go to the Owner, D9)`
**New file `src/sim/staff/queue_owner_job_command.gd`,** `class_name QueueOwnerJobCommand extends SimCommand`.
- The player's click: "Owner, do this" (D9). The UI (M1-13) issues it instead of the instant commands. Those stay as they are for scenarios, tests and `JobWork`.
- **Args:** `map_id: StringName`, `kind: StringName`, `target_id: int`, `cell: Vector2i`, `crop: StringName` (plant only).
  - `_init(p_map := &"", p_kind := &"", p_target := 0, p_cell := Vector2i.ZERO, p_crop := &"")`
  - `type_id()` returns `&"queue_owner_job"`
- **`validate`:**
  1. `kind` must be in `Job.CLICKABLE`; otherwise return `"Unknown job %s"`
  2. `StaffSystem.of(world)` must be non-null
  3. build the job (owner_only true; payload `{"crop": String(crop)}` for plant) and return `JobWork.check(world, job)`. So clicking an empty tank says "The tank is empty", exactly what the instant command says.
- **`apply`:** post it on the board, with `now_tick = world.tick`, and push the event `&"job_queued"` (entity = job id, data `{"kind": String(kind), "map": String(map_id)}`).
- **`args_to_dict` / `args_from_dict`:** keep the cell as `[x, y]`.

**New test `tests/sim/test_queue_owner_job.gd`** (`LivestockTestSupport.world_with_tank()`, with `var tank := LivestockTestSupport.tank_id_at(world, LivestockTestSupport.TANK_A)`):
1. `test_clicking_an_empty_tank_gives_the_tank_reason`: `GridTestSupport.run(world, QueueOwnerJobCommand.new(MAP, Job.FEED, tank, TANK_A))` returns `"The tank is empty"`, and the board is empty.
2. `test_clicking_a_full_hopper_is_rejected_and_an_empty_one_queues`:
   - `stock_salmon(...)`, then the click returns `"The feed hopper is full"`
   - set the tank's `feed = 0.0` (the pellets left over in the pile still cover it), and the click returns ""
   - the board has one job, with owner_only true, priority 100 and role `fish_handler`
   - a `job_queued` event was pushed
3. `test_double_click_queues_one_job`: the same click twice leaves board size 1.
4. `test_unknown_kind_is_rejected`: `Job.COOK` returns a reason that starts with `"Unknown job"`.
5. `test_command_round_trips_through_args`: `args_to_dict()`, then a fresh command's `args_from_dict()`, gives an equal `args_to_dict()`.

Run the tests, then the whole suite once. Commit.

## Rules
- Use typed GDScript and `##` docs on every class and public function. Keep each file under 400 lines.
- No Nodes, `Time` or `OS` in the sim, no global random, and iteration in sorted order (the board by id).
- Don't change any file outside `src/sim/staff/` and the new test files.

## When you're done
- Pass criteria:
  - every new test passes
  - the full suite shows only the known `tests/view` failures (15, missing LFS models), plus any M1-17 fallout the orchestrator has told you about; list anything else in your report
- Write `docs/handoff/reports/P02b.md`:
  - what you built
  - any deviation, and why
  - the test counts
  - draft card notes
