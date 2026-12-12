# P04c · M1-10 · Customer view: characters, bubbles and the lunch-rush scenario
Branch: `task/M1-10-customers` (continue it) · Follows P04b · Size: M
Design: `docs/handoff/design/M1-10_customers.md` §8. Read `docs/handoff/reports/P04b.md` first for what the flow built (names, events, the spawn helper).

## Goal
Real customers show up as beans on the restaurant map: queueing at the door, sitting, eating, hopping when happy, and puffing when they leave cross. A scenario shows a lunch rush with a queue at the door. The orchestrator takes the screenshots.

Commit after each step.

## Verified facts
- **`src/view/characters/staff_character_source.gd`** is the pattern. Read all of it: `refresh(world)` keeps one `CharacterSnapshot` per member in `_snaps`, `_check_revision()` bumps `revision()` when the (id, role, map) set changes, and `bind_driver()`/`unbind_driver()` follow `SimDriver.ticks_advanced`. `CharacterSource` (`character_source.gd`) is the abstract base: `characters_on(map_id)` and `revision()`.
- **`CharacterSnapshot`** (`character_snapshot.gd`): `make(id, role, map, pos)`, fields `pos_prev`, `pos_curr`, `facing`, `activity` (IDLE, WALK, SIT, EAT, HAPPY, IMPATIENT…), `held_item`, `bubble` (`BUBBLE_NONE`, `BUBBLE_DISH`, `BUBBLE_CLOCK`, `BUBBLE_HEARTS`…), `bubble_item`, `look_seed`. The role for customers is `&"customer"`.
- **Customer state** (`src/sim/restaurant/customers/`):
  - `CustomerGroup`: `id`, `map_id`, `segment`, `state` (QUEUED, TO_SEAT, ORDERING, WAITING, EATING, LEAVING), `members`, `state_min`, `impatient`, `satisfaction`, `leave_reason`
  - `Customer`: `id`, `pos_prev`, `pos_curr`, `facing`, `path`, `path_index`, `dish`, `served`
  - The groups live in `RestaurantSystem.of(world).restaurant(map_id).groups`; `restaurant_ids()` lists the maps.
- **`src/view/world_view.gd` `_show_characters`** (lines ~185–230) creates the StaffCharacterSource and shares it with every map's CharacterView. `StubCasts.source_for(scenario, map)` returns the scripted casts for `beans`, `stress_customers` and `shack`; when it returns one, the stub is used instead.
- **Debug command pattern:** `src/sim/restaurant/customers/debug_stub_pass_command.gd` (from P04b). Commands register automatically.
- **`debug_set_arrivals`** `{map, scale}` (P04b) scales the natural arrivals (`RestaurantState.arrival_scale`; 0 = none). Tests that spawn their own groups set the scale to 0 through `CustomerTestSupport.stop_arrivals`.

## Step 1: a debug command to spawn groups. Commit message `M1-10: debug_spawn_customers command`
- **`src/sim/restaurant/customers/debug_spawn_customers_command.gd`:**
  - args `{map, segment, size, count}`
  - validate: an interior map with a restaurant, a known segment, `size` 1..8, `count` 1..20
  - apply: `count` times `CustomerFlow.spawn(world, RestaurantSystem.of(world), r, segment, size)`, so the groups queue at the door like real arrivals.
    - `spawn` doesn't check room: its caller does. Apply the same rule as `CustomerFlow._arrivals`: customers + size > `max_customers`, or size > the free queue tiles (`CustomerStates.queue_tiles(...).size() - CustomerStates.queued_members(r)`), means turned away (`stats.turned_away += 1`, the `customer_left` event with reason `full`).
    - Share that check through a small `CustomerFlow.has_room(world, system, r, size) -> bool` that `_arrivals` uses too.
- Scenarios use it; the stress test of M0-11 may later.
- **Test** in `tests/sim/test_customer_flow.gd` (or a new `test_customer_debug.gd`): 3 groups of 2 land in the queue, the queue holds them in order, and validation rejects an unknown segment.

## Step 2: CustomerCharacterSource and PeopleCharacterSource. Commit message `M1-10: customer and people character sources`
- **`src/view/characters/customer_character_source.gd`** (`class_name CustomerCharacterSource extends CharacterSource`): like StaffCharacterSource, one snapshot per member of every group of every restaurant.
  - role `&"customer"`, map = the group's map
  - `look_seed` = the member id
  - positions and facing from the member
  - the activity and bubble from design §8, in a `static func pose_for(group, member) -> Array` returning `[activity, bubble, bubble_item]`, so it can be tested without a world:
    - moving (the member has path left to walk): WALK
    - QUEUED: IDLE, or IMPATIENT with a clock bubble when `impatient`
    - TO_SEAT: WALK
    - ORDERING: SIT
    - WAITING: SIT with a dish bubble (`bubble_item` = the member's dish; no bubble when the member ordered nothing), or IMPATIENT with a clock bubble when `impatient`
    - EATING: EAT
    - LEAVING, in the first 2 game minutes (`state_min < 2`): HAPPY with a hearts bubble when `satisfaction ≥ 70` and the reason is `done`; IMPATIENT for the reasons walkout, no_dish and patience. After that, WALK.
- **`src/view/characters/people_character_source.gd`** (`class_name PeopleCharacterSource extends CharacterSource`): holds a StaffCharacterSource and a CustomerCharacterSource.
  - `characters_on` returns both lists merged and sorted by id. Entity ids are unique across kinds.
  - `revision()` returns the sum of both revisions.
  - `refresh(world)`, `bind_driver()` and `unbind_driver()` call both.
  - `staff()` and `customers()` return the parts.
- **`world_view.gd`:** where it now makes a StaffCharacterSource for a real world, make a PeopleCharacterSource instead. Keep the stub-cast branch unchanged: `beans`, `stress_customers` and `shack` keep their scripted casts in this packet. Rename `_staff_source_active` to `_people_source_active` and fix its doc comment.
- **Tests:**
  - `tests/view/test_customer_character_source.gd`:
    - `pose_for` for every row above
    - `refresh` on a world with one spawned group of 2 gives 2 snapshots with role customer on the shack map, at the members' positions
    - the revision bumps when the group leaves and is removed
  - `tests/view/test_people_character_source.gd`: the Owner plus a group of 2 gives 3 characters on the right maps, sorted by id; the revision changes when a group arrives
  - Adapt `tests/view/test_staff_character_source.gd` only where it asserts that world_view holds a StaffCharacterSource: it now holds a PeopleCharacterSource whose `staff()` is one.

## Step 3: the lunch-rush scenario. Commit message `M1-10: lunch rush scenario`
- **`scenarios/lunch_rush.json`**, in the format of `scenarios/dock.json`:
  - `seed` 1010, `time` "12:00" (day 1 is a weekday)
  - **commands:**
    - `debug_stub_pass` `{map: "shack", minutes: 6, quality: 0.75, freshness: 90}`
    - `debug_spawn_customers` for `office` `{size: 2, count: 3}`, `local` `{size: 1, count: 3}` and `family` `{size: 2, count: 2}`
    - That is 8 groups and 13 people for 6 seats, so several groups queue at the door.
  - `advance_minutes` 4: the first groups are seated or walking, the rest queue on row 10
  - **camera presets** (`map: "shack"`): `default`, focus [9, 8], size 12, yaw_step 0, so the door at (12, 11), the queue on row 10 and the seats show; `wide`, focus [8, 6], size 15
  - `default_camera` "default"
  - `_note` and `description` saying what the shot shows
- **The scenario test:** the loader test runs every scenario (check `tests/sim/test_scenario_loader.gd` or `tests/integration/` for the "every scenario loads without errors" test). Make sure `lunch_rush` passes it.
- **Don't take screenshots.** The orchestrator shoots `lunch_rush` after your run.

## Check and commit
- Full suite, then `run_lint`. Everything must pass.
- Write `docs/handoff/reports/P04c.md`: what you built, and how many groups queue at minute 4 in the scenario (print it from a quick headless check or a test).
