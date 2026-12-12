# P04a · M1-10 · Customer data, state, seating and arrivals
Branch: `task/M1-10-customers`. The orchestrator creates it from main. Size: M.
Design: `docs/handoff/design/M1-10_customers.md`. It is binding. Read all of it, then §2–§5 again closely.

## Goal
Everything the customer flow (P04b) stands on:
- the tuning data
- the seat data
- the state classes with save
- the seat and queue helpers
- the arrival generator

There is no FSM yet. Write the tests first. Commit after each step.

## Verified facts
- **Balance sections:** `src/core/content/defs/balance_def.gd`, with `SECTIONS` and `read_section` (`match r.id`). `StaffTuning` (`staff_tuning.gd`) is the pattern for a tuning class with its own `static func read(r)`. The test fixture `tests/fixtures/content_min/balance.json` must get the new section too, or content_min fails to load.
- **ContentEntryReader:** `req_float`, `req_int`, `object(field, required)` (nested reader, call `.finish()` on it), `objects(field, required)`, `int_list(field, count, required, min, max)`, `opt_enum(field, allowed, fallback)`, `has(field)`, `error(field, msg)`.
- **`BuildingDef`** (`src/core/content/defs/building_def.gd`): `kind`, `size: Vector2i`, `seats: int`, and `read(r)`. Optional fields are read like `entry` (lines 76–110).
- **Rotation:** `WorldGrid.rotate_offset(local: Vector2i, size: Vector2i, rotation: int) -> Vector2i` (used by `src/sim/staff/map_doors.gd:58`). `PlacedStructure`: `id`, `def_id`, `origin`, `size` (after rotation), `rotation`, `rect()`. `WorldGrid.structures()` lists them.
- **Pathing:** `PathGrid.build(world, map_id)`, `is_walkable(cell)` and `find_path(from, to) -> Array[Vector2i]` (empty = unreachable; read `src/sim/staff/path_grid.gd` first).
- **Clock:** `world.clock.minute_of_day_whole()`, `weekday()` and `is_weekend()`. `world.rng(&"customers")` returns a `RandomNumberGenerator` (`randf`, `randi_range`). Never `randf()` alone.
- **`ArrivalWindow`** (`extends TimeWindow`): `days` (all, weekdays or weekends), `strength` (light, normal or strong), `contains(minute)`. `CustomerDef.arrivals`, `group_min`, `group_max` and `seats`. `world.content.all_customers()` is sorted by id.
- **The shack** (`NewGame.create_world(seed)`, map `NewGame.SHACK`): counter at (2, 5), rotation 0, 4×2; `table_2` at (9, 7), 3×1; the door at (12, 11). The entry tile is (12, 10).
- **State pattern:** RefCounted with `to_dict()` and `static func from_dict(d)`, reading through `DataRead.as_*`. `RestaurantState` (`src/sim/restaurant/restaurant_state.gd`) is the record you extend.
- **Save checks:** `world.entities.create(kind)` hands out ids and is saved by the world. Floats in saves go through `ExactFloat` where other state does (grep `ExactFloat` in `src/sim/machines/machine_state.gd` for the pattern).

## Step 1: tuning and seat data. Commit message `M1-10: customer tuning and seat data`
- **`CustomerTuning`** (`src/core/content/defs/customer_tuning.gd`): one typed field per key of design §2 with `##` docs, and `static func read(r)`.
  - `arrival_strength` is read as an object with exactly the keys light, normal and strong: `Dictionary[StringName, float]`.
  - `satisfaction_weights` is read as an object with exactly wait, quality, freshness, price, variety and seat. Error when they don't sum to 1 ± 0.001.
  - Ranges: probabilities and shares 0..1; minutes > 0; `max_customers` 1..1000; `queue_tiles` 1..64.
- **`BalanceDef`:** `var customers: CustomerTuning = CustomerTuning.new()`, `&"customers"` in `SECTIONS`, and the branch in `read_section`.
- **`data/balance.json`:** the `customers` section with the design values and a `_note` naming CONTENT §8 and the M1-10 design.
- **Fixture:** the same section goes into `tests/fixtures/content_min/balance.json`.
- **`BuildingDef`:**
  - `seat_kind: StringName` (opt_enum over counter, table and belt, default `&""`)
  - `seat_tiles: Array[Vector2i]`, from `"seat_tiles": [{"at": [x, y]}, ...]` (objects, each `int_list("at", 2, true)`)
  - Errors: seating buildings need a `seat_kind`, and `seat_tiles.size() == seats`. Every tile lies inside `size`. Non-seating buildings must not have them.
- **`data/buildings.json`:**
  - `counter`: `"seat_kind": "counter"`, `"seat_tiles": [{"at": [0, 1]}, {"at": [1, 1]}, {"at": [2, 1]}, {"at": [3, 1]}]`
  - `table_2`: `"seat_kind": "table"`, `"seat_tiles": [{"at": [0, 0]}, {"at": [2, 0]}]`
  - These two are the only seating buildings in `data/buildings.json` today.
- **The fixture `tests/fixtures/content_min/buildings.json`** has a seating `counter` without a size or seat data, and the new check would reject it. Give it `"size": [4, 2]` and the same `seat_kind` and `seat_tiles`. Then grep `tests/` for other inline building dicts with `"kind": "seating"` and fix them the same way.
- **CONTENT §8:** add the table "Customer flow numbers (M1-10)" with every key of design §2 and its meaning.
- **Tests** in `tests/data/` (look for the existing balance and building def tests and extend them):
  - the section reads every key
  - weights that don't sum to 1 give an error
  - seat data is read
  - a seating building without `seat_tiles` gives an error
  - a tile outside the size gives an error

## Step 2: state classes. Commit message `M1-10: customer, group, ticket, review and stats state`
- **New folder `src/sim/restaurant/customers/`** with `customer.gd`, `customer_group.gd`, `ticket.gd`, `review.gd` and `restaurant_stats.gd`, exactly the fields of design §3, with `##` docs.
  - Each class has `to_dict` and `from_dict`. Vectors are saved as `[x, y]` lists and floats through `ExactFloat`.
  - The state constants (`QUEUED`, `TO_SEAT`, `ORDERING`, `WAITING`, `EATING`, `LEAVING`) go on `CustomerGroup`, along with `const ENTITY_KIND := &"customer_group"`. `Customer.ENTITY_KIND := &"customer"`.
  - `CustomerGroup.size() -> int` returns `members.size()`.
- **`RestaurantState`:** the new fields of design §3, saved and loaded. `from_dict` of a dict without them gives empty lists, `next_ticket = 1` and `arrival_minute = -1`.
- **`RestaurantState.price_of(world, dish) -> int`:** the dish's `base_price` (0 for an unknown dish).
- **Tests** (`tests/sim/test_customer_state.gd`):
  - a round trip of each class through `to_dict`/`from_dict` gives equal dicts
  - a `RestaurantState` with 2 groups, 3 tickets, 1 review, stats and a stub pass round-trips
  - an old dict without the keys loads

## Step 3: seats and the queue. Commit message `M1-10: seats, entry tile and queue line`
- **`seat.gd`** (`class_name Seat`, RefCounted): `structure`, `index`, `kind`, `cell`, `facing: Vector2`, `approach: Array[Vector2i]`.
- **`customer_seating.gd`** (`class_name CustomerSeating`, static helpers): `seats_of(world, grid, structure) -> Array[Seat]`, `taken(r) -> Dictionary` (structure id → Array[int] of taken indexes), `find_seats(world, r, grid, path_grid, group, entry) -> Dictionary`, `entry_tile(grid, path_grid) -> Vector2i` (`(-1, -1)` without a door), and `queue_tiles(path_grid, entry, count) -> Array[Vector2i]`, as design §4 describes.
  - For `taken`: in P04a, every group in a state from TO_SEAT to EATING holds its seats.
  - **The path grid:** `RestaurantSystem` gets `func path_grid(world, map_id) -> PathGrid`, built lazily and dropped when a `structure_placed` or `structure_removed` event of that map is seen. Look at how `PathPlanner.apply_events` reads events, or simply rebuild in `tick` when such an event shows up in `world.events` for that map. It is never saved.
- **Tests** (`tests/sim/test_customer_seating.gd`, on `NewGame.create_world`):
  - the counter's 4 seats sit on row 6, x 2..5, facing (0, -1), each with approach (x, 7) first
  - the table's seats are (9, 7) and (11, 7), facing east and west
  - the counter rotated by 1 (place one on a small test interior with `PlaceStructureCommand` and rotation 1): the seat cells and facing rotate with it
  - the shack's entry tile is (12, 10), and its 8 queue tiles are (12..5, 10)
  - **find_seats:**
    - a local group of 2 (prefers counter) gets counter seats 0 and 1
    - a family of 2 (table) gets the table
    - with the table taken, a family of 2 gets counter seats (mismatch)
    - a group of 4 (no table fits it) with 1 counter seat taken gets nothing, because only 3 are free
    - a group of 2 with counter seat 1 taken gets seats 2 and 3, the first run of 2 consecutive free seats
    - a group of 2 with seats 1 and 3 taken gets seats 0 and 2: there is no run, so it takes the lowest free indexes
    - a table with one seat taken is not offered

## Step 4: arrivals. Commit message `M1-10: arrival curve, Poisson draw and segment pick`
- **`customer_arrivals.gd`** (`class_name CustomerArrivals`, static):
  - `curve(world, minute, weekday) -> float`
  - `active_segments(world, minute, weekday) -> Array` of `[CustomerDef, weight]`
  - `poisson(rng, lambda) -> int` (Knuth: L = exp(−λ), k = 0, p = 1; loop p *= randf() until p ≤ L; return k − 1. Cap at 50.)
  - `pick_segment(rng, segments) -> CustomerDef`: weighted, in id order
  - `groups_this_minute(world, r) -> Array` of `[CustomerDef, size]`: 0 when closed; otherwise λ from design §5, the draw, and a segment and size per group
  - The weekday rule: `weekdays` = `not is_weekend`, `weekends` = `is_weekend`, `all` = always. Write a `static func day_matches(days, weekend: bool)`.
  - P04a doesn't spawn anything; P04b uses `groups_this_minute`.
- **Tests** (`tests/sim/test_customer_arrivals.gd`):
  - curve: 1.0 on a weekday at 12:00 (office strong); 0.8 on a weekend at 12:30 (family and local normal); 0.2 at 15:00 (off-peak, if the shack were open then); 0.8 on a weekday at 11:15 (local only)
  - Poisson mean over 10,000 draws at λ 0.1 within 0.09..0.11, and at λ 3 within 2.9..3.1
  - pick_segment over 3,000 picks at a weekday 12:00: office is about 1.0 / 1.8 of the picks (accept 0.5..0.62)
  - `groups_this_minute` gives nothing when the restaurant is closed
  - the sum over the 120 minutes 11:30–13:30 on a weekday averages 12 ± 3 groups over 20 seeds

## Check and commit
- Run the full suite, then `run_lint`. Everything must pass. Files stay under 400 lines.
- Write `docs/handoff/reports/P04a.md`: what you built, the decisions you made, and anything for P04b.
