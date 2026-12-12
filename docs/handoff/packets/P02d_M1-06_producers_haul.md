# P02d · M1-06 · Job producers, hauling and the farm job effects
Branch: `task/M1-06-jobs-staff` (continue it) · Follows P02c · Size: L
Design: `docs/handoff/design/M1-06_jobs_staff.md` §6. Everything you need is restated here.

## Goal
Work appears on its own. Every few minutes, producers scan the tanks, plots and item buffers and post jobs. Staff and the Owner do them:
- feed and harvest fish
- harvest, water and flood plots
- **haul** crates from outputs and loose piles into storage, in two legs: pickup, then drop

Write the tests first. Commit after each step.

## Decisions (binding)
1. **Feeding.** The fish handler walks to the tank. The pellets come out of the map's storage when the work finishes (`FeedTankCommand`'s own logic). The walk to the shelf is skipped for M1; note it for polish.
2. **Auto-harvest** of a tank: post a job when at least `staff.auto_harvest_share` (data **0.5**) of the cohort weighs at least the species' `market_weight_kg`. It harvests only those fish (`min_kg` = market weight). A **clicked** harvest still takes every fish (`min_kg` 0).
3. **Haul.**
   - **Sources:** `OUTPUT` and `LOOSE` buffers with units, on any map.
   - **Targets:** `STORE` buffers on the same map, with `Inventory.room(...) > 0` for the item. Never the source's own owner, and **never the import hatch** (the owner structure's def has kind `&"import_hatch"`).
   - The nearest target wins: Manhattan distance from the source cell, then the lowest owner id. The player steers with storage filters.
   - One job carries at most one crate (`crate_units`) of one item, the source's first item by sorted id.
   - If the drop fails for lack of room, or because the target is gone, the leftovers become a **loose pile at the porter's tile** (`Inventory.drop_loose`), and the job fails with a reason. Nothing is ever lost.
4. **`StaffSystem.auto_jobs: bool = true`** (saved). When it is false, the producers don't run. Clicked jobs still work. **Tests of other systems** that a busy Owner would disturb set it to false in `before_each`, with the comment `# M1-06: this test is about <X>, not the Owner's chores`. Don't change their assertions.

## Verified APIs
```gdscript
# LivestockSystem.of(world): tanks_on(map_id) -> Array[TankState] (by id); tank(id) -> TankState
#   TankState: id, map_id, def_id, feed: float, cohort: Cohort (null when empty), func is_stocked() -> bool
#   Cohort: species: StringName, count: int, func count_at_or_above(sp: SpeciesDef, min_kg: float) -> int
#   world.content.species(id) -> SpeciesDef (market_weight_kg: float, feed_item: StringName)
#   world.content.balance().livestock.tank_feed_capacity: int (40)
# CropSystem.of(world): plots_on(map_id) -> Array[CropPlot] (by id); count_tiles(world, map_id, plot_id) -> {"empty","planted","ready"}
#   CropPlot: id, map_id, rect: Rect2i, crop: Array[StringName] (per tile, &"" = empty), well_fed: bool,
#     func is_paddy() -> bool, func is_wet(i: int) -> bool, func tile_count() -> int
# Inventory (src/sim/items/inventory.gd; static):
#   buffers_on(world, map_id) -> Array[ItemBuffer]     # every buffer on the map (tanks', plots', storages', loose, docks')
#   room(world, buffer, item) -> int ; put(world, buffer, stack) -> int (moves what fits; the stack keeps the rest)
#   take(world, buffer, item, max_qty) -> Array[ItemStack] ; drop_loose(world, map_id, cell, stacks, from_id := 0) -> bool
#   total_units(world, item := &"") -> int             # every buffer (NOT what staff carry)
# ItemBuffer: role (STORE/OUTPUT/INPUT/LOOSE), map_id, cell, owner_id, closed: bool, stacks: Array[ItemStack],
#   func units(item := &"") -> int ; func is_empty() -> bool
#   Don't keep ItemBuffer references across ticks: find them again by (map, cell, role, owner_id) and skip closed ones.
# world.map(id).structure(owner_id) -> PlacedStructure ; world.content.building(def_id) -> BuildingDef (.kind)
# StorageSystem.of(world).drop_loose(world, map_id, cell, stacks: Array[ItemStack]) (tests: make a loose pile)
# Test helpers:
#   LivestockTestSupport.world_with_tank(), TANK_A, tank_id_at(), stock_salmon() (20 salmon, hopper full,
#     and it leaves a loose pile of feed_pellet at FEED_PILE (9, 9)), run_minutes(world, minutes)
#   CropTestSupport.world() (every land plot owned, x 8-15 free to farm), paint(world, &"field_plot", rect) -> CropPlot,
#     advance(world, minutes), fast_forward(world, minutes); see tests/sim/test_crops.gd lines 50-90 for planting rice
```

## Step 0: review fix from P02c. Commit message `M1-06: a blocked last path cell re-plans too (review fix)`
In `StaffSystem._walk`, P02c exempted the **last** path cell from the walkability check, because "the goal can be solid". The orchestrator checked: `PathGrid.find_path` returns `[]` for a solid goal, and every staff test passes with the strict check. So the exemption only lets a member walk into a building placed on its goal tile.
- Make the check `if not grid.is_walkable(next):` again, and remove the `last` variable. `_request` recomputes the goals, so a blocked goal tile leads to a new one.
- Add `test_a_building_placed_on_the_goal_tile_makes_the_member_replan` to `test_staff_core.gd`:
  - a porter walks toward a haul cell 8 tiles away (post a `Job.HAUL` job with `target_id` 0 on a walkable cell straight on the board; `JobWork.goals` then returns `[cell]`, and after the shelf is placed, `_request` gets the tiles around it)
  - when it's halfway there, place a `storage_shelf` over the goal cell
  - the member never stands on a shelf tile, and at some tick it is `WORKING` on a walkable tile next to the shelf (the haul itself fails at the end until step 1; that's expected here)
- Run `test_staff_core`, then commit.

## Step 1: tuning and job effects. Commit message `M1-06: auto-harvest share, plot work per tile, haul legs`
- **`StaffTuning`:** add `auto_harvest_share: float`, read with `req_float(f, 0.0, 1.0, true)`. Add `"auto_harvest_share": 0.5` to the staff section of **both** `data/balance.json` and `tests/fixtures/content_min/balance.json`. Add this row to the CONTENT §1 table: `| Auto-harvest | Staff harvest a tank once half its fish are at market size (only those fish) |`. Extend `test_staff_tuning` to check it.
- **`JobWork.command_for`:** `harvest_tank` uses `DataRead.as_float(job.payload.get("min_kg"), 0.0)`.
- **`JobWork.work_minutes`:**
  - `plant` is the per-tile value × `count_tiles(...)["empty"]`
  - `harvest_plot` is the per-tile value × `["ready"]`, with a minimum of 1 tile
  - find the plot with `CropSystem.of(world).plot_at(world, job.map_id, job.cell)`
  - the other kinds are unchanged
- **Haul, two legs.**
  - Add `leg: int = 0` to `StaffMember` (saved).
  - The haul payload is `{"item": String, "role": String (source role), "to": [x, y], "to_owner": int}`. `job.target_id` = the source owner id (0 for a loose pile), and `job.cell` = the source cell.
  - `JobWork.goals(world, job, grid, from, leg := 0)`: leg 1 uses the `to_owner` structure's rect (`work_tiles`), or the `to` cell when that owner is gone.
  - `const CONTINUE := "continue"` in `JobWork`. `JobWork.finish` for haul:
    - **leg 0:** find the source buffer (same map, cell, role and owner_id, not closed). `Inventory.take(...)` up to `crate_units` of the item goes into `m.carry`.
      - nothing taken: return `"Nothing left to carry"`
      - otherwise return `CONTINUE`
    - **leg 1:** find the target buffer (STORE, owner `to_owner`, not closed) and `Inventory.put` each carried stack.
      - Anything left over goes through `Inventory.drop_loose(world, m.map_id, m.cell(), leftovers, m.id)`, and the reason is `"No room at the target"`.
      - `m.carry` is cleared either way.
      - Return "" when all of it fit.
- **`StaffSystem`:** when `finish` returns `CONTINUE`, set `m.leg = 1`, request a path to the leg-1 goals, and set the state to `WAITING_PATH`; the job stays reserved. When a job ends, reset `leg` to 0. If a member is removed or loaded with carried items and no job, it drops them as loose crates. Nothing is lost.

## Step 2: producers. Commit message `M1-06: JobProducers (feed, harvest, water, flood, haul) and auto_jobs`
**New file `src/sim/staff/job_producers.gd`,** `class_name JobProducers extends RefCounted`, with static functions only:
```gdscript
## Posts the jobs the world needs now, for every map (sorted ids), at most tuning.max_posts_per_scan in total.
static func scan(world: SimWorld, board: JobBoard, tuning: StaffTuning) -> int   # returns the number posted
```
For each map in sorted order:
1. **Tanks, by id.**
   - `feed`: `t.is_stocked()`, `t.feed < tuning.feed_refill_below * tank_feed_capacity` and `FeedTankCommand.new(map, t.id).validate(world) == ""`. The cell is the tank structure's origin.
   - `harvest_tank`: the market-size count is at least `auto_harvest_share * cohort.count` and greater than 0. The payload is `{"min_kg": sp.market_weight_kg}`.
2. **Plots, by id**, with cell `plot.rect.position`:
   - `harvest_plot` when `ready > 0`
   - for a field, `water` when it is not `well_fed` and a planted tile is not `is_wet`; for a paddy, `flood` when a planted tile is not wet
   - check with the instant command's `validate` before posting
3. **Haul.**
   - Sources come from `Inventory.buffers_on`: role OUTPUT or LOOSE, not closed, with units. Sort them by `(owner_id, cell.y, cell.x)`.
   - For each source, take its first item (sorted), find the target (decision 3) and post. Skip the source when there's no target.

Post with `board.post(Job.make(...), world.tick)`. A duplicate returns the existing id, and a cooldown returns 0. Count only new posts toward the cap.

**`StaffSystem.tick`:** after the path serve, and before the members are processed, add:
```gdscript
if auto_jobs and world.tick % tuning.scan_interval_ticks == 0:
    JobProducers.scan(world, board, tuning)
```
Add `var auto_jobs: bool = true` with a `##` doc, and include it in the save.

## Step 3: tests and fallout. Commit message `M1-06: producer and haul tests; isolate other systems' tests from the Owner`
**New file `tests/sim/test_job_producers.gd`:**
1. `test_a_hungry_tank_gets_fed_without_a_click`:
   - `world_with_tank()`, then `stock_salmon`, then `feed = 0.0`
   - add the Owner at (8, 8) with `add_member(world, &"owner", 5, "Owner", MAP, Vector2i(8, 8))`
   - run 60 game minutes: the tank's feed is > 0, and a `job_done` event with kind `"feed"` was seen
2. `test_a_hired_fish_handler_alone_keeps_a_tank_fed_for_3_days` **(card acceptance)**:
   - `world_with_tank()` and `stock_salmon`
   - drop 200 more `feed_pellet` loose at (10, 12)
   - add only a `fish_handler` at (8, 8). There is no Owner, so nobody hauls
   - run 3 game days with `LivestockTestSupport.run_minutes(world, 3 * 1440)`, checking every 250 ticks through its `each_tick` callable that `condition_report(world, tank).fed` is true
   - at the end, no fish were lost: the cohort count is 20
   - if run_minutes' callable can't count ticks, use a member variable as the counter
3. `test_ready_crops_are_harvested_and_hauled_to_storage`:
   - `CropTestSupport.world()`, then paint a field and plant rice the way `test_crops.gd` does
   - fast-forward until some tiles are ready (rice takes 2 days; use 3 days)
   - place a `storage_shelf` at (4, 4) and add the Owner at (6, 6)
   - run 120 game minutes: the plot has 0 ready tiles, and the shelf holds rice > 0
4. `test_a_dry_field_gets_watered`:
   - a planted field whose tiles are dry, not well fed (no well nearby), and the Owner
   - after 60 minutes, every planted tile `is_wet`
5. `test_haul_moves_loose_crates_into_storage_and_loses_nothing`:
   - small world, a shelf at (4, 4), 25 rice loose at (12, 12), and a `porter` at (8, 8)
   - every tick for 400 ticks, `Inventory.total_units(world, &"rice")` plus the rice carried by every member equals 25
   - at the end the shelf holds 25
6. `test_kitchen_hauls_never_target_the_import_hatch`:
   - `NewGame.create_world(6)`, then step once
   - drop 10 rice loose on the shack at (6, 8)
   - call `JobProducers.scan(world, board, tuning)` directly: the posted haul's `to_owner` is the shack **fridge**, never the hatch
   - fill the fridge to capacity (add rice to its buffer) and re-scan on a fresh board: no haul is posted for the pile
7. `test_auto_jobs_off_posts_nothing`: case 1's setup with `auto_jobs = false`. After 60 minutes the board is empty and the feed is still 0.

**Fallout.** Run the whole suite. Tests of other systems that now fail because the Owner or staff did a chore get `StaffSystem.of(world).auto_jobs = false` in their `before_each` or world helper, with the comment from decision 4. Never change their expectations.
- A world helper in `tests/support/` may set it once for all its users. Allowed: `livestock_test_support.gd`, `crop_test_support.gd`, `storage_test_support.gd` and `grid_test_support.gd`. Those small worlds have no Owner anyway, but they do get producers.
- `NewGame` worlds in tests keep the Owner. Set the flag only where a test breaks.

Commit.

## Rules
- Use typed GDScript and `##` docs everywhere. Keep each file under 400 lines. If `staff_system.gd` is near the limit, move the haul-leg handling into `StaffMovement` or a new `staff_haul.gd`.
- Use no randomness, and keep every scan in sorted order.
- Keep the instant commands unchanged.

## When you're done
- Pass criteria:
  - every new test passes
  - the full suite passes completely (628 before this packet; the 3D models are on this machine now, so there are no known view failures any more)
  - `run_lint` passes
  - every fallout fix is the `auto_jobs = false` line, listed by file in your report
- Write `docs/handoff/reports/P02d.md`, with the run time of test 2 (3 game days).
