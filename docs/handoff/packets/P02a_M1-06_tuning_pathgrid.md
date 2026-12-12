# P02a · M1-06 · Staff tuning data and the path grid
Branch: `task/M1-06-jobs-staff` (the orchestrator created it from `task/M1-17-dock-hatch`) · Size: M
Design: `docs/handoff/design/M1-06_jobs_staff.md` §2 and §9. Everything you need from it is restated here, so don't open it.

## Goal
Two pieces that need no staff yet:
1. A `staff` section in `data/balance.json`, read into a typed `StaffTuning`.
2. `PathGrid` and `PathPlanner`: per-map walkability on `AStarGrid2D`, incremental updates from structure events, and a request queue capped per tick.

Write the tests first. **Commit after each step below** with the message shown.

## Don't read these files
Everything you need from them is in this packet:
- `world_grid.gd`, `sim_world.gd`, `placement.gd`
- `balance_def.gd` (except the lines named below)
- `livestock_tuning.gd`
- `data/map.json` (72 KB: never read it whole)

Read a file only when a test fails and the error names it.

## Verified APIs
```gdscript
# WorldGrid (src/sim/world/world_grid.gd)
const TERRAIN_NAMES = [&"sea", &"shallow", &"sand", &"land", &"rock", &"road", &"floor", &"wall"]  # index = terrain int
enum Layer { GROUND, BUILDING, PIPE, BELT }        # LAYER_NAMES order; WorldGrid.Layer.BUILDING == 1
var id: StringName; var size: Vector2i
func in_bounds(x: int, y: int) -> bool
func terrain_at(x: int, y: int) -> int
static func terrain_name(terrain: int) -> StringName
func occupant(layer: int, x: int, y: int) -> int   # entity id, or 0 (EntityStore.NONE) when empty
func structure(entity_id: int) -> PlacedStructure  # null when gone
func structures() -> Array[PlacedStructure]        # sorted by id
# PlacedStructure: var id: int; var def_id: StringName; var origin: Vector2i; var size: Vector2i
#                  var layer: int; func rect() -> Rect2i
# SimWorld: var maps; func map(id) -> WorldGrid; func map_ids() -> Array[StringName] (sorted)
#           var content: ContentDB; var events: EventQueue; func step()
# world.content.building(def_id) -> BuildingDef   (BuildingDef.kind: StringName; the front door has kind &"door")
#   It returns null for MACHINES (rice_cooker, nigiri_station... are in machines.json but are placed
#   structures on the building layer too). A null def is not a door, so the structure blocks.
#   (world.content.placeable(def_id) finds either.)
# world.events.items() -> Array[SimEvent]          # SimEvent: type, entity, data
#   &"structure_placed": entity = structure id, data = {"map": String, "def": String, "origin", "size", "rotation"}
#   &"structure_removed": entity = structure id, data = {"map": String, "def": String, "refund"}
#   The structure is ALREADY GONE from the grid when you see structure_removed: PathGrid must remember
#   the rect it blocked, keyed by structure id.
#   Events are cleared at the START of world.step(), so after GridTestSupport.run(...) returns,
#   that tick's events are still in world.events.items().
# DataRead.as_string_name(v: Variant) -> StringName ; DataRead.as_int(v) -> int ; DataRead.as_array(v) -> Array
```
**Test helpers** (`tests/support/grid_test_support.gd`):
- `GridTestSupport.small_world()` returns a full world with one 16 × 16 map, `GridTestSupport.MAP` (`&"test"`):
  - x 0–1 is shallow, x 2–3 is sand, everything else is land
  - a rock at (5, 2)
  - a road on row y 7, x 4–7
  - tiles 0–7 × 0–7 are owned
- `GridTestSupport.run(world, cmd) -> String` runs one tick. It returns "" when the command was applied.
- `PlaceStructureCommand.new(map_id, def_id, origin)`. Its `placed_id` holds the new id after the run.
- `RemoveStructureCommand.new(map_id, structure_id)`.
- `storage_shelf` is 2 × 1 on the building layer, at 300 c. The small world has enough coins.
- `NewGame.create_world(seed)` builds the real game:
  - `NewGame.FARM` (`&"farm"`) is 256 × 256
  - `NewGame.SHACK` (`&"shack"`) has its front door at (12, 11) on a wall tile; (12, 10) is the floor tile inside it

**AStarGrid2D** (Godot 4.7, a RefCounted, allowed in the sim):
- Setup: set `region = Rect2i(Vector2i.ZERO, size)`, `cell_size = Vector2.ONE`, `diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES`, and `default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE`, and the same for `default_estimate_heuristic`. Then call `update()`.
  - `update()` resets every point to walkable, so set the solid points after calling it.
- `set_point_solid(cell, solid)`, `is_point_solid(cell)`, `is_in_boundsv(cell)`.
- `get_id_path(from, to) -> Array[Vector2i]` includes both ends, and returns an empty array when there is no path. It also returns an empty array when `from` is solid, so snap the start first (see below).

## Step 1: tuning data. Commit message `M1-06: staff tuning section (balance.json, StaffTuning)`
**New file `src/core/content/defs/staff_tuning.gd`,** `class_name StaffTuning extends RefCounted`. Follow the pattern of `LivestockTuning`: typed fields with `##` docs, and a `static func read(r: ContentEntryReader) -> StaffTuning` that doesn't call `finish()`. Fields and their ranges for `req_*`:

| Field | Reader and range |
|---|---|
| `walk_tiles_per_min: float` | `req_float(f, 0.0, 100.0, true)` |
| `path_requests_per_tick: int` | `req_int(f, 1, 1000)` |
| `assign_interval_ticks: int` | `req_int(f, 1, 600)` |
| `scan_interval_ticks: int` | `req_int(f, 1, 6000)` |
| `max_posts_per_scan: int` | `req_int(f, 1, 10000)` |
| `unreachable_retry_minutes: float` | `req_float(f, 0.0, 1440.0)` |
| `map_transfer_minutes: float` | `req_float(f, 0.0, 120.0)` |
| `skill_speed_step: float` | `req_float(f, 0.0, 1.0)` |
| `feed_refill_below: float` | `req_float(f, 0.0, 1.0)` |
| `ff_jobs_per_step: int` | `req_int(f, 0, 100)` |
| `farm_shift: TimeWindow` | the nested object `farm_shift`, read like this:<br>`var o := r.object("farm_shift", true)`<br>`if o: TimeWindow.read_into(t.farm_shift, o); o.finish()` |
| `restaurant_shift_margin_minutes: int` | `req_int(f, 0, 240)` |
| `job_priority: Dictionary[StringName, int]` | the nested object; one `req_int(key, 0, 1000)` per key in `const PRIORITY_KEYS: Array[StringName] = [&"clicked", &"feed", &"harvest_tank", &"harvest_plot", &"water", &"flood", &"haul"]`, then `finish()` |
| `work_minutes: Dictionary[StringName, float]` | the nested object; one `req_float(key, 0.0, 600.0)` per key in `const WORK_KEYS: Array[StringName] = [&"feed", &"harvest_tank", &"plant", &"harvest_plot", &"water", &"flood", &"haul"]`, then `finish()` |
| `hire_candidates: Array[StaffCandidateDef]` | `for c in r.objects("hire_candidates", true): out.append(StaffCandidateDef.read(c)); c.finish()` |

**New file `src/core/content/defs/staff_candidate_def.gd`,** `class_name StaffCandidateDef extends RefCounted`. Its fields:
- `display_name: String`, read with `req_string("name")`
- `role: StringName`, read with `req_enum("role", BalanceDef.WAGE_ROLES)`
- `skill: int`, read with `req_int("skill", 1, 5)`
- `map: StringName`, read with `req_key("map")`

It has a `static func read(r) -> StaffCandidateDef`.

**Changes to `src/core/content/defs/balance_def.gd`.** These are the only parts of it you need:
- Line 18: append `&"staff"` to `SECTIONS`, after `&"wages"`.
- After the `# wages` fields, add:
  ```gdscript
  # staff
  ## Staff, jobs and pathing tuning (M1-06, CONTENT §1).
  var staff: StaffTuning = StaffTuning.new()
  ```
- In `read_section`'s `match`, add a branch before `_:`:
  ```gdscript
  &"staff":
      staff = StaffTuning.read(r)
  ```

**Data.** Append this section to the end of **both** `data/balance.json` **and** `tests/fixtures/content_min/balance.json`:
```json
{
  "id": "staff",
  "walk_tiles_per_min": 1.33, "path_requests_per_tick": 20, "assign_interval_ticks": 5,
  "scan_interval_ticks": 25, "max_posts_per_scan": 50, "unreachable_retry_minutes": 30,
  "map_transfer_minutes": 2, "skill_speed_step": 0.1, "feed_refill_below": 0.5, "ff_jobs_per_step": 6,
  "farm_shift": {"from": "06:00", "to": "18:00"}, "restaurant_shift_margin_minutes": 60,
  "job_priority": {"clicked": 100, "feed": 60, "harvest_tank": 50, "harvest_plot": 50, "water": 40, "flood": 40, "haul": 30},
  "work_minutes": {"feed": 2, "harvest_tank": 10, "plant": 0.5, "harvest_plot": 0.5, "water": 3, "flood": 3, "haul": 0.5},
  "hire_candidates": [
    {"name": "Mika", "role": "fish_handler", "skill": 1, "map": "farm"},
    {"name": "Tomo", "role": "farmer", "skill": 1, "map": "farm"},
    {"name": "Ren", "role": "porter", "skill": 1, "map": "farm"},
    {"name": "Aiko", "role": "cook", "skill": 2, "map": "shack"},
    {"name": "Sora", "role": "server", "skill": 1, "map": "shack"},
    {"name": "Kai", "role": "dishwasher", "skill": 1, "map": "shack"}
  ],
  "_note": "M1-06, CONTENT 1. walk_tiles_per_min 1.33 = the M1-07 stub's 1.6 tiles per real second at 1x. plant and harvest_plot are minutes per tile; haul is per pickup and again per drop. hire_candidates is the fixed M1 list (the hiring board is M2-14)."
}
```

**`docs/CONTENT.md` §1.** Add these rows to the constants table, after the "Owner map transfer" row:
```
| Staff walking speed | 1.33 tiles per game minute (1.6 tiles per real second at 1×) |
| Path requests | At most 20 served per tick; the rest wait in a queue |
| Farm shift | 06:00–18:00. Restaurant staff: one hour before opening to one hour after closing |
| Work times | Feed 2 min, harvest a tank 10 min, water or flood 3 min, plant or harvest 0.5 min per tile, haul 0.5 min per pickup and per drop. Each skill level above 1 works 10% faster |
| Job priorities | Clicked (Owner) 100, feed 60, harvest 50, water and flood 40, haul 30 |
```

**Existing test to update.** `tests/data/test_content_db.gd`, `test_balance_sections`: the expected message gains the section. It should end in `... livestock, storage, wages, staff)`. This is the only expected change.

**New test `tests/data/test_staff_tuning.gd`:**
- `test_staff_section_reads_every_field`: `ContentDB.shared().balance().staff` has `walk_tiles_per_min == 1.33`, `path_requests_per_tick == 20`, `farm_shift.start_minute == 360` and `end_minute == 1080`, `job_priority[&"clicked"] == 100`, `work_minutes[&"harvest_tank"] == 10.0`, 6 hire candidates, and `hire_candidates[3].role == &"cook"` with `skill == 2` and `map == &"shack"`.
- `test_a_bad_staff_value_is_reported`: copy the real texts the way `test_content_db.gd` does with its `_with` helper (read its first 40 lines to see how), set `walk_tiles_per_min` to 0, and assert that exactly one error line starts with `balance.json [staff] walk_tiles_per_min`.
- `test_a_candidate_needs_a_wage_role`: set the role of candidate 0 to `"astronaut"`, then assert exactly one error line that contains `hire_candidates[0].role`.

Run the tests. Commit.

## Step 2: PathGrid. Commit message `M1-06: PathGrid (walkability from terrain and buildings, incremental updates)`
**New file `src/sim/staff/path_grid.gd`,** `class_name PathGrid extends RefCounted`. One map's walkability. It is not saved: it is always rebuilt from the grid.

**The walkability rule:**
- A tile is walkable when:
  - its building-layer occupant is a structure whose def has kind `&"door"`, **or**
  - it has no building-layer occupant **and** its terrain is `sand`, `land`, `road` or `floor`
- `sea`, `shallow`, `rock` and `wall` block.
- The ground, pipe and belt layers never block.

**Members:**
```gdscript
const WALKABLE_TERRAIN: Array[StringName] = [&"sand", &"land", &"road", &"floor"]
var map_id: StringName
var size: Vector2i
## How many times the whole grid was built (1 after build; incremental updates don't count).
var full_builds: int = 0
var _astar: AStarGrid2D
var _blockers: Dictionary[int, Rect2i] = {}     # building-layer structure id -> the rect it covers
var _cache: Dictionary[Vector4i, Array] = {}    # (from.x, from.y, to.x, to.y) -> path; cleared on any change

static func build(world: SimWorld, map_id: StringName) -> PathGrid
static func terrain_walkable(terrain: int) -> bool
func is_walkable(cell: Vector2i) -> bool          # false out of bounds
func on_structure_placed(world: SimWorld, structure_id: int) -> void   # looks the structure up; ignores non-building layers
func on_structure_removed(world: SimWorld, structure_id: int) -> void  # uses _blockers; makes each cell walkable again if its terrain is
func find_path(from: Vector2i, to: Vector2i) -> Array[Vector2i]        # [] when none; [from] when from == to; returns a COPY of any cached array
func snap_start(cell: Vector2i) -> Vector2i       # cell itself if walkable, else the nearest walkable cell within Chebyshev radius 2,
                                                  # ties by (distance, y, x); Vector2i(-1, -1) if none
func work_tiles(rect: Rect2i, from: Vector2i) -> Array[Vector2i]
    # the walkable cells 4-adjacent to rect and outside it, sorted by Manhattan distance to `from`, then y, then x
func reachable_goal(from: Vector2i, goals: Array[Vector2i], max_tries: int = 4) -> Array[Vector2i]
    # snaps `from`, tries the first max_tries goals in order, and returns the first non-empty path (from the snapped start); [] if none
```
**How `build` works:**
1. Set up the AStarGrid2D as described above and call `update()`.
2. Set terrain solids per tile.
3. For each structure in `grid.structures()` on `WorldGrid.Layer.BUILDING`:
   - a door makes its rect walkable
   - any other structure makes its rect solid, and is recorded in `_blockers`
4. Set `full_builds = 1`.

Every on_* change clears `_cache`. Keep the cache under 512 entries: clear it when it is full.

**New test `tests/sim/test_path_grid.gd`** (`small_world()` unless stated otherwise):
1. `test_terrain_walkability`: (0, 0) shallow → false; (2, 0) sand → true; (8, 8) land → true; (5, 2) rock → false; (5, 7) road → true; (-1, 0) → false.
2. `test_paths_go_around_rocks_without_cutting_corners`: the path from (4, 2) to (6, 2):
   - it is not empty and doesn't contain (5, 2)
   - each step is at most 1 in x and y
   - each diagonal step has both of its orthogonal neighbours walkable
3. `test_a_placed_building_blocks_and_removal_frees_it`:
   - place `storage_shelf` at (4, 4)
   - after `grid.on_structure_placed(world, cmd.placed_id)`, cells (4, 4) and (5, 4) are not walkable
   - remove it, call `on_structure_removed`, and both are walkable again
   - `full_builds` stays 1 throughout (the updates were incremental)
4. `test_find_path_after_a_change_uses_the_new_layout`:
   - get a path from (3, 4) to (7, 4), so the cache is filled
   - place shelves at (4, 3), (4, 4) and (4, 5) (a wall 2 tiles wide), calling `on_structure_placed` after each
   - the new path from (3, 4) to (7, 4) avoids every shelf cell
5. `test_snap_start_and_reachable_goal`:
   - `snap_start((5, 2))` (the rock) returns a walkable cell at Chebyshev distance 1
   - `reachable_goal((4, 2), [(0, 0), (1, 1), (6, 2)])` returns a path ending at (6, 2); the first two goals are shallow
   - with 5 goals where only the 5th is reachable, it returns `[]` (only `max_tries` are tried)
6. `test_work_tiles_ring_a_shelf`: for a shelf at (4, 4), that is rect (4, 4, 2, 1), and `from` (8, 4):
   - the result is the 6 cells around it, `[(6, 4), (5, 3), (5, 5), (4, 3), (4, 5), (3, 4)]`. Check the sort rule by hand and fix the expected list if your hand count differs from this one; don't change the rule
7. `test_the_shack_door_is_walkable_and_its_walls_are_not`:
   - with `NewGame.create_world(3)`, build the grid for `NewGame.SHACK`
   - (12, 11) is walkable, (11, 11) and (13, 11) are not, and (12, 10) is walkable
   - a path from (12, 10) to (12, 11) exists

Run the tests. Commit.

## Step 3: PathPlanner. Commit message `M1-06: PathPlanner (per-map grids, request queue, per-tick cap, save)`
**New file `src/sim/staff/path_request.gd`,** `class_name PathRequest extends RefCounted`:
- fields `requester: int`, `map_id: StringName`, `from: Vector2i`, `goals: Array[Vector2i]`
- `to_dict()`, with cells as `[x, y]` arrays
- `static func from_dict(d) -> PathRequest`

**New file `src/sim/staff/path_result.gd`,** `class_name PathResult extends RefCounted`:
- fields `requester: int`, `ok: bool`, `cells: Array[Vector2i]`
- `func goal() -> Vector2i`, which returns the last cell, or (-1, -1)

**New file `src/sim/staff/path_planner.gd`,** `class_name PathPlanner extends RefCounted`:
```gdscript
var _grids: Dictionary[StringName, PathGrid] = {}
var _queue: Array[PathRequest] = []
var _results: Dictionary[int, PathResult] = {}
## Requests served in the latest serve() call (cache hits count too, so a cache never changes behaviour).
var served_last_tick: int = 0

func grid(world: SimWorld, map_id: StringName) -> PathGrid      # builds it the first time; null for an unknown map
func apply_events(world: SimWorld) -> void   # structure_placed / structure_removed -> the right map's grid (only grids already built)
func request(requester: int, map_id: StringName, from: Vector2i, goals: Array[Vector2i]) -> void
    # replaces a queued request of the same requester in place (keeps its queue position), else appends
func cancel(requester: int) -> void
func is_queued(requester: int) -> bool
func serve(world: SimWorld, cap: int) -> void
    # clears _results; pops up to `cap` requests from the front (FIFO); for each,
    # cells = grid.reachable_goal(from, goals); stores PathResult(ok = not cells.is_empty())
func take_result(requester: int) -> PathResult      # null until served; removes it
func queue_size() -> int
func to_dict() -> Dictionary                         # {"queue": [request dicts]}: grids and results are not saved
static func from_dict(data: Dictionary) -> PathPlanner
```

**New test `tests/sim/test_path_planner.gd`:**
1. `test_serve_respects_the_cap`:
   - queue 30 requests (requesters 1..30, all (8, 8) → [(9, 9)]), then `serve(world, 20)`
   - `served_last_tick == 20` and `queue_size() == 10`
   - requesters 1..20 have results and 21..30 return null
   - serve again: 10 are served and the queue is empty
2. `test_cache_hits_still_count`: 30 identical requests → the first `serve(world, 20)` serves 20.
3. `test_rerequest_keeps_the_queue_position`: queue 1, 2 and 3, then request 1 again with a new goal. A serve with cap 1 serves requester 1, with the new goal.
4. `test_unreachable_is_a_failed_result`: a goal at (0, 0) (shallow) gives `ok == false` and empty cells.
5. `test_apply_events_updates_a_built_grid`:
   - call `grid(world, MAP)` first
   - place a shelf at (4, 4) through `GridTestSupport.run`, then `apply_events(world)`
   - (4, 4) is not walkable
6. `test_queue_round_trip_is_deterministic`:
   - build two worlds the same way and queue the same 5 requests in planner A
   - B = `PathPlanner.from_dict(A.to_dict())`
   - serve both with cap 5, and every result is equal: `ok`, and `cells` compared as arrays

Run the tests, then the whole suite once. Commit.

## Rules
- Typed GDScript everywhere. Put a `##` doc comment on every class and every public function. Keep each file under 400 lines.
- No Nodes, `Time`, `OS` or `Input` in `src/sim` and `src/core`. No `randf` or `randi`, because nothing here needs randomness.
- Iterate in sorted order wherever order shows in a result.

## When you're done
- Pass criteria:
  - every new test passes
  - the full suite shows only the 15 known `tests/view` failures (missing LFS models)
  - the 13 M1-17 fallout failures are fixed on this branch by an earlier packet; if any of them still show up, list them in your report and leave them alone
- Write `docs/handoff/reports/P02a.md`:
  - what you built
  - any deviation from this packet, and why
  - the test counts
  - draft "Notes for next agent" lines for the M1-06 card
