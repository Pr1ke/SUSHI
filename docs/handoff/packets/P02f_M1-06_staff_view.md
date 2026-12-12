# P02f · M1-06 · Staff on screen: StaffCharacterSource
Branch: `task/M1-06-jobs-staff` (continue it) · Follows P02e2 · Size: M
Design: `docs/handoff/design/M1-06_jobs_staff.md` §10.

## Goal
The bean view shows the real staff and the Owner from `StaffSystem`, through the existing `CharacterSource` contract (M1-07). Nothing else in the character view changes.

## Decisions (binding)
- **The stub casts stay for their own scenarios** (`beans`, `stress_customers`, `shack`) as view fixtures, until M1-10 brings real customers and deletes them.
  - Every other world uses the new `StaffCharacterSource`.
  - `WorldView._show_characters` picks the stub only when `StubCasts.source_for(...)` returns one.
- **Role mapping to `CharacterSnapshot.ROLES`:** the sim's `farmer` is the view's `farmhand`, and `owner` stays `owner`. The other roles have the same names.
- **Activity while `WORKING`,** by job kind:
  - `feed`, `harvest_tank` → `WORK_NET`
  - `plant`, `harvest_plot`, `water`, `flood` → `WORK_PLANT`
  - `operate` → `WORK_CHOP`
  - `cook`, `wash` → `WORK_STIR`
  - `haul`, `serve`, `clear` → `IDLE` (they carry instead)
  - any other state → `IDLE`. Walking is implied by the moving position.
- **`held_item`** is `carry[0].item` while the member carries something.
- **`bubble`** is `BUBBLE_ALERT` while `m.alert`.
- **`look_seed`** is `m.look_seed` (0 = use the id).
- **Members in `TRANSFER` or `OFF_SHIFT` are not shown.** They are absent from `members_on`.
- **`revision()`** changes whenever the set of shown `(id, role, map_id)` changes. Compare a signature array each refresh.

## Verified APIs
```gdscript
# CharacterSource (src/view/characters/character_source.gd): override
#   func characters_on(map_id: StringName) -> Array[CharacterSnapshot]   # stable order (by id), the source's own objects
#   func revision() -> int
# CharacterSnapshot fields: id, role, map_id, pos_prev, pos_curr, facing, activity, held_item, bubble, bubble_item, look_seed
#   constants: IDLE, WORK_NET, WORK_PLANT, WORK_CHOP, WORK_STIR, BUBBLE_NONE, BUBBLE_ALERT
# SimDriver (autoload, src/app/sim_driver.gd): var world: SimWorld ; signal ticks_advanced(ticks: int, events: Array[SimEvent])
#   StubCharacterSource.bind_driver()/unbind_driver() (src/view/characters/stub_character_source.gd lines 138-147) show the pattern.
# WorldView._show_characters / _share_characters: src/view/world_view.gd lines 180-207 (read only that range).
# StaffSystem.of(world): members_on(map_id) (by id), board.job(id) -> Job (kind)
# StaffMember: id, role, map_id, pos_prev, pos_curr, facing, state, job_id, carry, alert, look_seed
```

## Step 1: the source. Commit message `M1-06: StaffCharacterSource (staff and the Owner as beans)`
**New file `src/view/characters/staff_character_source.gd`,** `class_name StaffCharacterSource extends CharacterSource`:
```gdscript
func refresh(world: SimWorld) -> void       # updates snapshots in place from StaffSystem; creates/drops as members come and go
func bind_driver() -> void                  # follows SimDriver.ticks_advanced, calling refresh(SimDriver.world)
func unbind_driver() -> void
static func view_role(sim_role: StringName) -> StringName
static func activity_for(job_kind: StringName) -> StringName
```
Keep one snapshot object per member id, and reuse it across refreshes: the view keeps references.

**New test `tests/view/test_staff_character_source.gd`.** It uses no scene nodes, so it runs without the LFS models.
1. `test_snapshots_follow_the_members`:
   - with `GridTestSupport.small_world()`, add the Owner at (8, 8) and a `farmer` at (10, 10), then `refresh`
   - `characters_on(&"test")` gives 2 snapshots, by id, with the roles `owner` and `farmhand`
   - the positions equal the members' positions
2. `test_working_poses_and_carrying`:
   - a fish handler in `WORKING` on a feed job → `WORK_NET`
   - a porter carrying rice → `held_item == &"rice"`
   - a member with `alert` → `BUBBLE_ALERT`
3. `test_revision_changes_only_when_the_cast_changes`:
   - two refreshes with only movement in between give the same revision
   - adding a member changes it
   - a member changing `map_id` changes it
4. `test_snapshot_objects_are_reused`: the same object is returned before and after a refresh.
5. `test_transfer_and_off_shift_are_hidden`: a member in `TRANSFER` is absent from both maps.

Commit.

## Step 2: wiring. Commit message `M1-06: WorldView shows the real staff (stubs stay for their scenarios)`
- **`WorldView._show_characters`:**
  - if `StubCasts.source_for(...)` returns a stub, keep today's behaviour
  - otherwise, create (or reuse) a `StaffCharacterSource`, `bind_driver()`, `refresh(world)` once, and `characters.set_source(...)` it
- **`_share_characters`:** give interior views the same source, whichever kind it is. Keep a member `_character_source: CharacterSource` instead of comparing with `_stub_cast`.
- **Unbind the old source** when the world changes. Look at how `_stub_cast.unbind_driver()` is done.
- **Doc comments:** update the comments that say "M1-06 replaces this".
- **New scenario `scenarios/staff.json`:**
  - copy the shape of `scenarios/livestock.json`: seed, `time` "08:00", commands
  - commands: the livestock tank setup (sea intake, `stock_fry` with 10 salmon, `debug_spawn_items` of 80 feed pellets), then `hire_staff` with candidate 0 (fish handler), 1 (farmer) and 2 (porter)
  - `advance_minutes` 30
  - camera presets: `default` on the farm, framed on the tanks at (42, 116), size 22; `gate` at (60, 131), size 12
  - `_note`: "M1-06: real staff (Owner, fish handler, farmer, porter) doing jobs; for the bean screenshot check."
- **Run `test_staff_character_source`, the `tests/view` folder, and the full suite.** View tests that already failed (the LFS models are missing) may still fail. No *other* view test may start failing.

Commit.

## Not in this packet
**Screenshots.** The models are LFS pointers on this machine, so the orchestrator takes and checks them after `git lfs pull`.

## When you're done
- Write `docs/handoff/reports/P02f.md`, including the list of `tests/view` failures before and after your change. The two lists must be identical.
