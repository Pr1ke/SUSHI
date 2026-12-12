# P02e · M1-06 · The Owner crosses between the farm and the restaurant
Branch: `task/M1-06-jobs-staff` (continue it) · Follows P02d · Size: M
Design: `docs/handoff/design/M1-06_jobs_staff.md` §5. Everything you need is restated here.

## Goal
1. A clicked job on another map sends the Owner there: walk to the door, pass through (2 game minutes, hidden), appear on the other side, do the job.
2. With nothing left to do there, the Owner comes back to the home map.

Ordinary staff never change maps (GDD §11).

**State of the branch:** P02d and P02d-2 are done.
- Hauling works in two legs (`StaffMember.leg`, `JobWork.CONTINUE`), and `JobProducers` posts work on its own while `StaffSystem.auto_jobs` is true.
- Carried crates are put down whenever a member loses its job (`_drop_carry`). Keep that true for every new path you add, such as a transfer that fails.

Write the tests first. Commit after each step.

## Decisions (binding)
- **Door tiles.**
  - **Outdoor side:** the entry tile of the facade that links the interior. That's the structure on the outdoor map whose `interior_map_id == <interior>` and whose def kind is **`restaurant`**. The export dock also carries `interior_map_id`, so always filter by kind.
  - **Interior side:** that map's `MapDef.staff_entrance`, which is (12, 10) in the shack.
- **The entry tile** comes from a new optional field, `BuildingDef.entry: Vector2i` (default `(-1, -1)`, meaning none). It's a local offset in the unrotated footprint frame, and may lie outside the footprint.
  - World tile = `s.origin + WorldGrid.rotate_offset(entry, def.size, s.rotation)`.
  - When a facade has no entry, fall back to the first of `PathGrid.work_tiles(s.rect(), s.origin)`.
  - Data: the `shack` def gets `"entry": [4, 5]`, giving farm tile (82, 155) under the south wall. The view packet checks it against the model's door.
- **Interior to interior** goes through the outdoor map (two transfers). M1 has one outdoor map. Use the first outdoor map in sorted ids.
- **The home map** is a new `StaffMember.home_map` field (saved), set by `add_member` to its map. The Owner's home is the farm.
- **Returning:** at an assignment round, an Owner who is idle and away from home, with no open clicked job anywhere and no job `best_for` would give on the current map, heads home through the door.

## Verified APIs
```gdscript
# WorldGrid.rotate_offset(local: Vector2i, footprint: Vector2i, rotation: int) -> Vector2i   (static)
# PlacedStructure: origin, size, rotation, def_id, interior_map_id: StringName, func rect() -> Rect2i
# world.map(id): kind (WorldGrid.KIND_OUTDOOR / KIND_INTERIOR), structures() (by id)
# world.content.building(def_id) -> BuildingDef (kind, size, and the new entry)
# BuildingDef.read: fields are read in BuildingDef.read(r) (src/core/content/defs/building_def.gd lines 84-115);
#   add `def.entry = ...` right after `def._read_water(r)`, using r.int_list("entry", 2, false) like MapDef does.
# StaffTuning.map_transfer_minutes (2.0)
```

## Step 1: entry data. Commit message `M1-06: BuildingDef.entry and the shack's entry tile`
- `BuildingDef.entry` gets a `##` doc. It is accepted only on the `restaurant` kind. On any other kind, report `r.error("entry", "only applies to restaurant buildings")`.
- `data/buildings.json`: on the shack entry (`"id": "shack"`), add `"entry": [4, 5]` and extend its `_note` with ` Staff enter at local (4, 5), the tile under the door (M1-06).`
- **Test** (`tests/data/test_content_grid.gd` or a new `tests/data/test_building_entry.gd`):
  - the shack's entry is (4, 5)
  - `entry` on a `storage_shelf` is an error with the message above
  - the shack facade's world entry tile in a new game is (82, 155), and it is walkable in `PathGrid.build`

Commit.

## Step 2: transfer and return. Commit message `M1-06: the Owner crosses maps for clicked jobs and returns home`
**New file `src/sim/staff/map_doors.gd`,** `class_name MapDoors extends RefCounted`, with static functions only:
```gdscript
## The tile on `from_map` where a member leaves toward `to_map` (one hop; see next_hop). (-1, -1) if none.
static func exit_tile(world: SimWorld, from_map: StringName, to_map: StringName) -> Vector2i
## The tile on `to_map` where a member arriving from `from_map` appears. (-1, -1) if none.
static func arrival_tile(world: SimWorld, to_map: StringName, from_map: StringName) -> Vector2i
## The next map on the way from `from_map` to `to_map`: `to_map` itself when either is outdoor,
## else the first outdoor map (sorted ids).
static func next_hop(world: SimWorld, from_map: StringName, to_map: StringName) -> StringName
## The world entry tile of facade structure `s`, from BuildingDef.entry, or the work-tile fallback.
static func entry_tile(world: SimWorld, s: PlacedStructure) -> Vector2i
```
**`StaffMember`:**
- New fields: `home_map: StringName`, `transfer_to: StringName = &""`, `transfer_left_min: float = 0.0` (ExactFloat in saves).
- New state: `TRANSFER := &"transfer"`.

**`StaffSystem`:**
- **`_assign`, for a job on another map, Owner only:**
  - reserve it and set `m.transfer_to = MapDoors.next_hop(...)`
  - request a path to `[MapDoors.exit_tile(world, m.map_id, m.transfer_to)]`
  - set the state to `WAITING_PATH`
  - if the exit tile is (-1, -1) or there is no path, call `_unreachable`
- **Arrival:** when `transfer_to` is set, arriving goes to `TRANSFER` (not `WORKING`) with `transfer_left_min = tuning.map_transfer_minutes`, and pushes `&"staff_left_map"` (entity m.id, `{"from", "to"}`).
- **`TRANSFER` each tick:**
  1. count down
  2. at 0: `old = m.map_id`, `m.map_id = m.transfer_to`, `place_at(MapDoors.arrival_tile(world, m.map_id, old))`, clear `transfer_to`
  3. push `&"staff_arrived_map"`
  4. if the member has a job: on the job's map, request the job's goals; otherwise (`next_hop` again), keep hopping
  5. with no job (going home), become `IDLE`
- **Returning home:** at an assignment round, an Owner who is `IDLE`, with `m.map_id != m.home_map`, no `board.has_open_clicked()` and `best_for(...)` returning null on this map, sets `transfer_to = next_hop(map, home)` and walks to the exit tile (no job).
- **`characters_on`-style queries:** add `func members_on(map_id) -> Array[StaffMember]` (by id). It skips members in `TRANSFER`, because they are between maps.

**Where the code goes.** `staff_system.gd` is about 360 lines already. Put the TRANSFER countdown, the arrival on the new map and the return-home decision in a new file, `src/sim/staff/staff_transfer.gd` (`class_name StaffTransfer extends RefCounted`, static functions that take `(system: StaffSystem, world: SimWorld, m: StaffMember, tuning: StaffTuning)`). `StaffSystem` calls them from `_act`, `_arrive` and `_assign`. Keep `staff_system.gd` under 400 lines.

**New test `tests/integration/test_owner_crossing.gd`** **(card acceptance)**. Use `NewGame.create_world(8)` and step once. **Set `StaffSystem.of(world).auto_jobs = false` in all three tests** with the comment `# M1-06: this test is about the crossing, not the Owner's chores`. Since P02d the Owner does farm chores by itself, so without the flag it would wander off to feed the tank and never come straight back.
1. `test_the_owner_crosses_to_the_shack_for_a_clicked_job_and_comes_back`:
   - The clicked job must be valid on the shack. Use a `plant`-free kind that works on the interior: put 10 rice loose on the shack at (6, 8) and post an **owner_only haul job** straight on the board, with `Job.make(Job.HAUL, NewGame.SHACK, 0, Vector2i(6, 8), tuning, true, payload)`, where the payload targets the shack fridge (`to_owner` = the fridge's id, `to` = its origin, `role` = "loose", `item` = "rice"). Clicked hauls aren't a UI feature; this only drives the crossing.
   - Step up to 3 game hours, recording the Owner's `map_id` and state each tick. Then assert, in order:
     - it walked to (82, 155) on the farm
     - it was in `TRANSFER` for `ceili(2.0 / 0.12)` ±1 ticks, and was absent from `members_on` both maps meanwhile
     - it appeared at (12, 10) on the shack, and the haul finished (`job_done`), with the rice in the fridge
     - it transferred back and ended `IDLE` on the farm at (82, 155) or nearby
     - `staff_left_map` / `staff_arrived_map` events were seen twice each
2. `test_staff_never_cross_maps`:
   - add a `porter` on the farm, and post a non-owner haul job on the shack
   - after 600 ticks, the porter is still on the farm and never took the job
3. `test_save_during_transfer`:
   - save and load while the Owner is in `TRANSFER`
   - both worlds reach the same `state_hash()` after 300 more ticks, and the Owner lands on the shack in both

Run the tests, then the whole suite. Commit.

## Rules
- Use typed GDScript and `##` docs. Keep each file under 400 lines, and split `staff_system.gd` again if needed.
- Use no randomness, and iterate in sorted order.
- Don't touch the view.

## When you're done
- Pass criteria:
  - the full suite passes completely (no known failures any more)
  - `run_lint` passes
- Write `docs/handoff/reports/P02e.md`.
