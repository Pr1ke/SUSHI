# M1-10 · Customers v1: design (binding for the packets)
Card: `docs/tasks/M1_vertical_slice.md` § M1-10. Read: GDD §9.7, CONTENT §8, TECH §4.5 and §7.

## 1. What exists already
- **Content:**
  - `CustomerDef` (`data/customers.json`: family, local, office): `arrivals` (`ArrivalWindow`: days all, weekdays or weekends; from and to; strength light, normal or strong), `group_min`/`group_max`, `budget_per_person`, `patience_minutes`, `likes` (tags), `seats` (belt, counter, table, any) and `style_affinity`.
  - `DishDef`: `ingredients`, `station`, `base_price`, `tags`, `unlock`.
  - `BuildingDef.kind == &"seating"` with `seats`: `counter` (4×2, stools on the south row, guests face north) and `table_2` (3×1: a stool, the table, a stool).
  - The balance has a `restaurant` section with `arrival_groups_per_hour: 6`.
- **Restaurant:**
  - `RestaurantSystem` (order `TickOrder.RESTAURANT`, 1100) keeps one `RestaurantState` per interior map: name, opening hours, `menu` (the start dishes), `is_open`, surfaces.
  - The shack (16 × 12) has the counter at (2, 5), `table_2` at (9, 7), and the door at (12, 11) in the south wall. Customers step in at (12, 10).
- **Clock and money:**
  - `GameClock.weekday()` (day 1 = weekday 0) and `is_weekend()`.
  - `WalletSystem.add(world, coins, &"sales")`. The ledger files unknown reasons under their own name, so `sales` needs no code.
- **Pathing:**
  - `PathGrid.build(world, map_id)`, `find_path(from, to) -> Array[Vector2i]` (empty when unreachable) and `is_walkable(cell)`.
  - Structures block their rect.
  - Positions in tiles, standing at the cell centre (`Vector2(cell) + Vector2(0.5, 0.5)`), like `StaffMember`.
- **View (M1-07):**
  - `CharacterView` draws `CharacterSnapshot`s from one `CharacterSource`.
  - Snapshot activities include IDLE, WALK, SIT, EAT, HAPPY, IMPATIENT and BOW.
  - Bubbles: dish (with `bubble_item`), clock, hearts, alert and greet.
  - `world_view.gd` shares one source with every map's CharacterView. The stub casts (`StubCasts`, for the scenarios `beans`, `stress_customers` and `shack`) stay as view fixtures (see §8).

## 2. Data
- **New balance section `customers`** → `CustomerTuning` (`src/core/content/defs/customer_tuning.gd`, like `StaffTuning`), read into `BalanceDef.customers`. It is also added to `SECTIONS` and to the test fixture `tests/fixtures/content_min/balance.json`.

  | Key | Value | Meaning |
  |---|---|---|
  | `arrival_strength` | `{"light": 0.4, "normal": 0.8, "strong": 1.0}` | The time-of-day curve of an active window |
  | `arrival_off_peak` | 0.2 | The curve while open with no window active |
  | `max_customers` | 200 | Across all restaurants (TECH §4.5); arrivals past it are turned away |
  | `queue_tiles` | 8 | The queue line, one member per tile |
  | `walk_tiles_per_min` | 1.33 | The same speed as staff (CONTENT §1) |
  | `order_minutes` | 1.0 | Seated → tickets |
  | `serve_wait_max_minutes` | 45 | Seated without all plates for this long → walkout |
  | `eat_minutes` | 12 | |
  | `max_stay_minutes` | 120 | The watchdog: a group older than this leaves (reason `stuck`) |
  | `impatient_at` | 0.3 | The share of patience left (queue) or of the serve wait left at which a group turns impatient |
  | `review_chance` | 0.5 | A group that ate posts a review with this chance; walkouts always do |
  | `reviews_kept` | 100 | Reviews kept per restaurant, the newest last |
  | `wait_grace_minutes` | 10 | |
  | `variety_full_dishes` | 12 | GDD §9.5 |
  | `seat_mismatch` | 0.6 | Seat score when not on a preferred seat kind |
  | `sold_out_penalty` | 15 | Satisfaction points per member whose first pick was sold out |
  | `like_weight` | 2.0 | Order weight per matching like |
  | `satisfaction_weights` | `{"wait": 0.3, "quality": 0.25, "freshness": 0.15, "price": 0.15, "variety": 0.05, "seat": 0.1}` | Must sum to 1 (the validator checks this) |

- **Building data, `buildings.json`:**
  - `counter`: `"seat_kind": "counter"`, `"seat_tiles": [[0,1],[1,1],[2,1],[3,1]]`
  - `table_2`: `"seat_kind": "table"`, `"seat_tiles": [[0,0],[2,0]]`
  - `BuildingDef` reads both: `seat_kind` is one of counter, table or belt; `seat_tiles` are local cells inside the size, one per seat. The validator checks that `seat_tiles.size() == seats` for seating buildings.
- **CONTENT §8:** add a short "Customer flow numbers (M1-10)" table with the values above.

## 3. State (`src/sim/restaurant/customers/`)
- **`Customer`** (RefCounted, `to_dict`/`from_dict`), one member of a group:
  - `id`: an entity id of kind `&"customer"`
  - `pos_prev`, `pos_curr: Vector2`; `facing: Vector2`
  - `path: Array[Vector2i]`, `path_index: int`
  - `seat: int`: the index into the group's seats, -1 when it has none
  - `dish: StringName` (what it ordered), `ticket: int` (0 when none), `served: bool`, `quality: float`, `freshness: float`
  - `first_pick_sold_out: bool`
- **`CustomerGroup`:**
  - `id`: an entity id of kind `&"customer_group"`
  - `map_id`, `segment`, `state`, `members: Array[Customer]`
  - `seat_structure: int` (0 = none) and `seat_indexes: Array[int]`
  - `state_min`: minutes in the current state; `age_min`: minutes since arrival
  - `queue_min`, `wait_min`: totals for satisfaction
  - `impatient: bool`, `satisfaction: float`, `leave_reason: StringName`
  - **States:** `QUEUED`, `TO_SEAT`, `ORDERING`, `WAITING`, `EATING` and `LEAVING`, as `&"..."` constants.
- **`Ticket`:** `id` (per restaurant, from `RestaurantState.next_ticket`), `dish`, `group`, `member` (its index), `tick` (when ordered).
- **`Review`:** `tick`, `day`, `segment`, `size`, `score` (0..100), `stars` (1..5), `dishes: Array[StringName]`, `low: StringName` (the weakest satisfaction component, for the M3-07 feed text).
- **`RestaurantStats`:** counters `arrived`, `seated`, `served_plates`, `ate`, `left_patience`, `walked_out`, `turned_away`, `closed_out`, `no_dish`, `stuck`, `revenue`. They are reset by nobody yet; M3 adds day buckets.
- **`RestaurantState` gains** `groups: Array[CustomerGroup]`, `tickets: Array[Ticket]` (the open ones, oldest first), `next_ticket: int` (starts at 1), `reviews: Array[Review]`, `stats: RestaurantStats`, `sold_out: Array[StringName]` (M1-11 fills it; M1-10 only reads it), `stub_pass: Dictionary` (see §6), and `arrival_minute: int` (the last whole game minute handled, -1 at first). All of it goes into `to_dict` and `from_dict`. Old saves without these keys load as empty.

## 4. Seats and the queue (`customer_seating.gd`, static helpers)
- **`seats_of(world, structure) -> Array[Seat]`**, where `Seat` is a small value class (RefCounted) with:
  - `structure`, `index`, `kind`
  - `cell`: `s.origin + WorldGrid.rotate_offset(seat_tile, def.size, s.rotation)`, the helper that `MapDoors` uses for the staff entry
  - `facing`: the unit vector toward the first 4-neighbour of `cell` (N, E, S, W order) that lies inside the structure rect and is not a seat tile
  - `approach`: the walkable 4-neighbours of `cell` outside the rect, the one opposite `facing` first, then N, E, S, W
- **Taken seats** are those named by `seat_structure`/`seat_indexes` of the groups in states TO_SEAT to EATING, and by LEAVING groups that haven't left their seat yet (members not yet walked off). Simplest: free a group's seats when it enters LEAVING.
- **`find_seats(world, r, group) -> {structure, indexes}`:**
  - Tables are exclusive: a table with any taken seat is not free. Counters are shared.
  - Candidates are the seating structures of the map with at least `size` free seats.
  - Rank by the position of the structure's `seat_kind` in the segment's `seats` list (`any` matches every kind; kinds not in the list come after all listed ones), then by fewest free seats (best fit), then by structure id.
  - Counter seats: the lowest-index run of `size` consecutive free seats, else the lowest free indexes.
  - Every chosen seat must have a path from the entry tile to one of its approach tiles. Otherwise skip that structure.
  - Returns `{}` when nothing fits.
- **Entry tile:** the walkable 4-neighbour of the map's `door` structure, N, E, S, W order. Cache it per map.
- **Queue tiles:**
  - Start at the entry tile and add tiles, each time stepping west if that tile is walkable and not yet in the line, else north, else east.
  - Stop at `queue_tiles` tiles or when stuck.
  - In the shack this is row 10, from x = 12 down to x = 5.
  - Cache per map and rebuild on `structure_placed` and `structure_removed` for that map.
- **Path grids:** `RestaurantSystem` keeps its own `PathGrid` per interior map (built lazily, rebuilt after a structure event on that map, never saved). Paths are found synchronously: interior maps are tiny.

## 5. The flow (`customer_flow.gd` and `customer_arrivals.gd`, static helpers called by `RestaurantSystem.tick`, per restaurant by map id, groups by id)
- **Arrivals (`customer_arrivals.gd`):**
  - On each new whole game minute while `is_open`:
    - λ = `arrival_groups_per_hour` / 60 × curve; the reputation and style factors are 1 (card)
    - curve = the largest `arrival_strength` among the segments' windows active now (days rule plus `contains(minute)`), or `arrival_off_peak` when none is active
    - draw `n ~ Poisson(λ)` with Knuth's method on `world.rng(&"customers")`
    - for each new group: the segment is picked by weight among the active ones (the weight is its window's strength; when off-peak, every segment whose days match, weight 1, ids sorted); the size is `randi_range(group_min, group_max)` on the same stream
  - A group spawns only if the customer total stays ≤ `max_customers` and the queue has free tiles for every member. Otherwise `turned_away += 1` and push `customer_left` with reason `full`.
  - New members stand on the entry tile. The group is QUEUED and each member walks to its queue tile.
  - Push `customer_arrived` `{map, segment, size}`.
- **Every tick, in this order:**
  1. **Walk:** each member moves along its path by `walk_tiles_per_min × dt`, like `StaffMovement.walk` (`pos_prev` = the old `pos_curr`, `facing` = the step direction).
  2. **QUEUED:**
     - `state_min` and `queue_min` grow, and patience = `patience_minutes − queue_min`.
     - At `impatient_at` × patience left: `impatient = true` and push `customer_impatient`.
     - At 0: LEAVING with reason `patience`, and `left_patience += 1`.
     - **Seating:** in queue order, every QUEUED group for which `find_seats` succeeds goes TO_SEAT (a smaller group may pass one that doesn't fit). Each member paths to its seat's first reachable approach tile. Push `customer_seated` `{map, structure}`. The queue tiles of the remaining groups shift forward and their members re-path.
  3. **TO_SEAT:** a member that reaches its approach tile snaps onto the seat (`pos_curr` = seat cell centre, `facing` = the seat facing). When all are seated: ORDERING, and `seated += 1`.
  4. **ORDERING:** after `order_minutes`, each member picks a dish (§5a) and gets a `Ticket`. Push `customer_ordered` `{map, dishes}`. If nobody could order: LEAVING with reason `no_dish`, and `no_dish += 1`. Otherwise WAITING.
  5. **WAITING:**
     - `wait_min` grows.
     - At `impatient_at` of `serve_wait_max_minutes` left: impatient, and push `customer_impatient`.
     - When every member with a ticket is served: EATING.
     - At `serve_wait_max_minutes`: LEAVING with reason `walkout`, and `walked_out += 1`. Cancel the group's open tickets.
  6. **EATING:** after `eat_minutes`: pay, rate, then LEAVING with reason `done`, and `ate += 1`.
     - **Pay:** the sum of `price_of(dish)` over the served members. `RestaurantState.price_of` returns `base_price` for now (the menu prices come later). Add it with `WalletSystem.add(world, total, &"sales")`, add it to `revenue`, and push `customer_paid` `{map, coins}`.
  7. **LEAVING:**
     - Free the seats.
     - Each member paths from its cell (for a seated member, its approach tile) to the entry tile.
     - When all are there, or a path fails: destroy the entities, remove the group, and push `customer_left` `{map, reason, satisfaction}`.
  8. **Watchdog:** a group with `age_min > max_stay_minutes` that isn't LEAVING goes LEAVING with reason `stuck` (`stuck += 1`). A LEAVING group older than `max_stay_minutes + 30` is removed on the spot.
- **Closing:** at `restaurant_closed`, QUEUED groups leave with reason `closed` (`closed_out += 1`, no review). Seated groups carry on. No arrivals while closed.

### 5a. Ordering (`customer_menu.gd`)
- The candidates are the menu dishes with `price_of(dish) ≤ budget_per_person`.
- Weight = `1 + like_weight × matches`. A like matches a dish tag, or an ingredient item id that equals the like or starts with `like + "_"` (so `salmon` matches `salmon_portion`).
- **The first pick** is weighted on `world.rng(&"customers")` over all candidates, sold-out dishes included. If it is in `r.sold_out`, set `first_pick_sold_out` and pick again among the candidates that aren't sold out. No candidate left means the member doesn't order.
- Push no event per member: `customer_ordered` carries the list.

### 5b. Serving (the M1-11 seam)
- `CustomerFlow.oldest_ticket(r, dish) -> Ticket` (null when there is none).
- `CustomerFlow.serve(world, map_id, ticket_id, quality: float, freshness: float) -> bool`:
  - sets the member's `served`, `quality` (0..1) and `freshness` (0..100)
  - removes the ticket, adds 1 to `served_plates`, and pushes `customer_served` `{map, ticket, dish}`
  - false when the ticket is unknown
- M1-11's servers call `serve` when the plate reaches the seat.

## 6. The stub pass (until M1-11)
- **`DebugStubPassCommand`** (`debug_stub_pass`, args `{map, minutes, quality, freshness}`) sets `r.stub_pass`. `minutes ≤ 0` clears it.
- While it is set, every tick serves each open ticket older than `minutes` with the stub quality and freshness, oldest first.
- It is registered like the other debug commands and saved with the restaurant.
- M1-11 keeps it as a debug tool.

## 7. Satisfaction and reviews (`customer_satisfaction.gd`)
- **Components, each 0..1:**
  - `wait = clamp(1 − max(0, queue_min + wait_min − wait_grace_minutes) / (2 × patience_minutes), 0, 1)`
  - `quality`: the mean `quality` of the served members, 0 when none
  - `freshness`: the mean `freshness` / 100 of the served members
  - `price = clamp(1 − 0.5 × mean price / budget_per_person, 0, 1)`
  - `variety = min(1, menu size / variety_full_dishes)`
  - `seat`: 1 on a preferred kind (or `any`), else `seat_mismatch`
- **Score:** `100 × Σ weight × component − sold_out_penalty × (members with first_pick_sold_out)`, clamped to 0..100.
  - Walkouts, `no_dish` leavers and `stuck` groups score `min(score, 20)`.
  - Queue leavers (`patience`, `closed`, `full`) get no score and no review.
- **Stars:** `clamp(1 + floor(score / 20), 1, 5)`.
- **Review:** walkouts always post one; a group that ate posts one when `randf() < review_chance`. Keep the newest `reviews_kept`. Push `review_posted` `{map, stars, score}`.
- Rating and reputation come in M3-07. M1-10 only stores the records.

## 8. View (`src/view/characters/`)
- **`CustomerCharacterSource`** (like `StaffCharacterSource`): one snapshot per member, role `customer`, `look_seed` = the member id. Activities:
  - WALK while moving
  - IDLE while queued, or IMPATIENT with a `clock` bubble when `impatient`
  - SIT while ORDERING
  - SIT with a `dish` bubble (`bubble_item` = the dish) while WAITING, IMPATIENT with a `clock` bubble when impatient
  - EAT while EATING
  - HAPPY with a `hearts` bubble for the first 2 game minutes of LEAVING when satisfaction ≥ 70
  - IMPATIENT for those first 2 minutes when the reason is walkout, no_dish or patience
  - WALK after that
- **`PeopleCharacterSource`:** a composite source (staff + customers) that concatenates both lists and sums their revisions. `world_view.gd` uses it wherever it now uses the StaffCharacterSource.
- **Stub casts:** they stay for `beans` and `stress_customers`. The `shack` scenario switches to real customers (a stub pass, lunch time) only if its screenshot test still passes. Otherwise it keeps its cast; note it on the card.
- **Scenario `scenarios/lunch_rush.json`:**
  - weekday 12:00, the stub pass at 6 minutes
  - `advance_minutes` 40, so the queue is longer than the 6 seats
  - a camera on the shack covering the door and the queue

## 9. Fast-forward (TECH §7, an M1-10 subset)
- `RestaurantSystem.fast_forward` runs the same flow as `tick` with the 30-minute step, cut into 1-minute sub-steps, so arrivals, timers and walking stay exact.
- The view sees nothing during FF, so this is cheap enough: at 6 groups per hour and 192 tiles, about 30 sub-steps per FF step.
- The aggregate "expected customers × stock" model of TECH §7 needs the kitchen. M1-11 and M1-15 replace the sub-steps with it if the benchmark needs that. Note this on the card.

## 10. Tests (acceptance)
- **The card's integration test:**
  - 4 counter seats, 2 table seats, the stub pass at 5 minutes
  - a weekday from 11:00 to 14:30
  - the arrivals counted from 11:30 to 13:30 are about 6 per hour (accept 8–16 over the 2 hours for a fixed seed, and check 3 seeds)
  - every group that arrived either ate or left (`ate + left_patience + walked_out + no_dish + closed_out + turned_away == arrived`) once everyone is gone
- **Watchdog:** in the same run, no group is ever older than 120 game minutes, and `stuck == 0`.
- **Unit tests:**
  - the Poisson draw mean over 10,000 draws
  - segment choice by window and days
  - the seat ranking (preferred kind, best fit, table exclusive)
  - the seat cells under rotation
  - the queue tiles in the shack
  - ordering (budget, likes, sold out)
  - the satisfaction maths
  - serve/oldest_ticket
  - closing sends the queue home
  - save/load in the middle of a rush gives the same hash after 600 more ticks as a world that wasn't saved
- **Determinism:** the same seed gives the same stats.

## Packet plan
- **P04a:** data and state:
  - `CustomerTuning` with the balance section, BuildingDef `seat_kind`/`seat_tiles` with validation, and CONTENT §8
  - Customer, CustomerGroup, Ticket, Review, RestaurantStats and the RestaurantState fields with save
  - Seat, the seating helpers (seats_of, find_seats, entry tile, queue tiles) and the arrivals (curve, Poisson, segment pick)
  - their unit tests
- **P04b:** the flow:
  - walking, the FSM, ordering, tickets, serve, the stub pass command, satisfaction, reviews, the watchdog, closing and FF
  - the acceptance integration tests and save/load
- **P04c:** the view:
  - `CustomerCharacterSource`, `PeopleCharacterSource`, the world_view wiring and `scenarios/lunch_rush.json`
  - the orchestrator takes the screenshots
