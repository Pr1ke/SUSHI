# P04b · M1-10 · The customer flow (FSM, tickets, stub pass, satisfaction, reviews)
Branch: `task/M1-10-customers` (continue it) · Follows P04a · Size: L
Design: `docs/handoff/design/M1-10_customers.md`. It is binding: §5–§7, §9 and §10 are this packet. Read `docs/handoff/reports/P04a.md` first for what P04a built and decided.

## Goal
Groups walk in, queue, sit, order, get served (by the stub pass for now), eat, pay, rate and leave. Every group always leaves, and the card's acceptance tests pass.

Write the tests first. Commit after each step.

## Verified facts
- **What P04a built:** `CustomerTuning` (`world.content.balance().customers`), `BuildingDef.seat_kind`/`seat_tiles`, and in `src/sim/restaurant/customers/`:
  - the state classes Customer, CustomerGroup, Ticket, Review and RestaurantStats
  - Seat and `CustomerSeating` (`seats_of`, `taken`, `find_seats`, `entry_tile`, `queue_tiles`)
  - `CustomerArrivals.groups_this_minute(world, r)`
  - `RestaurantSystem.path_grid(world, map_id)`
  - `RestaurantState`: groups, tickets, next_ticket, reviews, stats, sold_out, stub_pass, arrival_minute, and `price_of`
- **Walking pattern:** `src/sim/staff/staff_movement.gd`, `walk()`. Copy the budget loop (tiles per minute × dt; step cell to cell; `pos_prev` = the old `pos_curr` at the start of the tick; `facing` = the step direction), not the job parts.
- **`RestaurantSystem.tick` and `fast_forward`** (`src/sim/restaurant/restaurant_system.gd`) call `_sync` and `_update_open`. The closing moment is where `_update_open` pushes `EVENT_CLOSED`.
- **Debug command pattern:** `src/sim/items/debug_spawn_items_command.gd` (type_id, args, validate, apply). Registration is automatic: `CommandRegistry.shared()` registers every `SimCommand` subclass under `res://src/`.
- `WalletSystem.add(world, coins, &"sales")`.
- `world.entities.create(kind)` / `destroy(id)`.
- `world.rng(&"customers")`.
- **Events:** `world.events.push(type, entity, data)`.
- **The shack world:** `NewGame.create_world(seed)`. The Owner exists, and staff auto jobs don't matter here. `DebugSetTimeCommand` or `world.clock` sets the time; read `tests/sim/test_restaurant.gd` `_run_to` for how its tests move the clock.
- **Test running:** one tick is 0.12 game minutes, so one game hour is 500 ticks. Add `tests/support/customer_test_support.gd` with `advance(world, minutes)`, which loops `world.step()` over `GameClock.ticks_from_minutes(minutes)` like `CropTestSupport.advance`, plus a `spawn` helper.

## Step 1: the flow core. Commit message `M1-10: customer flow (arrive, queue, seat, order, wait, eat, leave)`
- **`src/sim/restaurant/customers/customer_flow.gd`** (`class_name CustomerFlow`, static): `step(world, system, r, dt_min)` runs design §5 in its order for one restaurant:
  - arrivals on each new whole minute (`r.arrival_minute`)
  - walk
  - the states
  - the watchdog
  - Groups are handled by id, members by index.
- **Keep it under 400 lines** by splitting:
  - `customer_walk.gd` (path following, plus `send_to(world, system, member, map, target)`, which finds a path or teleports when there is none)
  - `customer_menu.gd` (ordering, design §5a)
  - `customer_flow.gd` (states and arrivals)
- `RestaurantSystem.tick` calls `CustomerFlow.step` for each restaurant after `_update_open`.
- **Closing:** when `_update_open` closes a restaurant, `CustomerFlow.close(world, system, r)` sends the QUEUED groups home (design §5).
- **Tickets:** they are created in ORDERING. `CustomerFlow.oldest_ticket(r, dish)` and `CustomerFlow.serve(world, map_id, ticket_id, quality, freshness) -> bool`, per design §5b.
- **Pay:** in EATING → LEAVING with reason `done`.
- **Events:** design §5 lists them: `customer_arrived`, `customer_seated`, `customer_ordered`, `customer_impatient`, `customer_served`, `customer_paid` and `customer_left`. Entity = the group id; data always has `map`.
- **Tests** (`tests/sim/test_customer_flow.gd`). Use a test helper that adds one group of a chosen segment and size straight into the queue (`CustomerFlow.spawn(world, system, r, segment, size)` is fine as a public function; arrivals use it too). Set `r.stub_pass` by hand in this step.
  1. a local group of 1 at 12:00 with the stub pass at 5 min walks in, sits at the counter, orders, is served, eats, pays (coins up by the dish price, a `sales` ledger entry) and leaves; the counters `seated`, `served_plates` and `ate` are 1
  2. without a stub pass the group walks out after `serve_wait_max_minutes`; `walked_out` is 1; no coins; its tickets are gone
  3. with all 6 seats taken, a new group waits in the queue, turns impatient (one `customer_impatient` event), and leaves at its patience; `left_patience` is 1
  4. a family of 4 can't fit at the table, so it takes the counter when all 4 counter seats are free
  5. closing at 14:30 sends the queue home (`closed_out`), while seated groups finish
  6. every member of a seated group stands on its seat cell
  7. the queue is drawn in order: the second group's members stand on the tiles right after the first group's

## Step 2: the stub pass command. Commit message `M1-10: debug_stub_pass command`
- **`src/sim/restaurant/customers/debug_stub_pass_command.gd`:**
  - args `{map, minutes, quality, freshness}`
  - validate: an interior map with a restaurant; quality 0..1; freshness 0..100
  - apply sets `r.stub_pass` (`minutes ≤ 0` clears it)
  - registered automatically; assert `CommandRegistry.shared().has_type(&"debug_stub_pass")` in a test
- **In `CustomerFlow.step`:** serve the stubbed tickets, oldest first (design §6).
- **Tests:** the command validates and applies; a ticket older than `minutes` is served with the stub quality; the stub survives save/load.

## Step 3: satisfaction and reviews. Commit message `M1-10: satisfaction, stars and reviews`
- **`customer_satisfaction.gd`** (`class_name CustomerSatisfaction`, static): `components(world, r, group) -> Dictionary`, `score(world, r, group) -> float`, `stars(score) -> int`, and `review(world, r, group)`, following design §7.
  - The score is computed when a group starts LEAVING, for the reasons that get one.
  - Push `review_posted`.
- **Tests:** the component maths for chosen numbers (e.g. a wait of 30 with patience 20 gives 0.5 with grace 10); a walkout is capped at 20 and always posts a review; queue leavers post none; reviews are kept at `reviews_kept`; stars at 0, 19, 20, 99 and 100.

## Step 4: fast-forward, watchdog and save. Commit message `M1-10: customer fast-forward, watchdog and save`
- **`RestaurantSystem.fast_forward`** cuts its `dt` into 1-minute sub-steps of `CustomerFlow.step` (design §9).
- **The watchdog** of design §5 step 8.
- **Save:** groups and tickets are saved with the restaurant (P04a). `load_state` → the cached grids are rebuilt lazily.
- **Tests:**
  - save/load in the middle of a lunch rush: a world saved at 12:15, loaded, and run 600 more ticks gives the same `world.state_hash()` as the original run (grep `state_hash` in `tests/` for an existing save round-trip test to copy)
  - 2 hours of fast-forward from 11:00 on a weekday with the stub pass: groups arrive and eat (`ate > 0`), and the counters add up (see step 5)

## Step 5: the acceptance tests. Commit message `M1-10: customer acceptance tests (lunch, watchdog)`
- **`tests/integration/test_customers_lunch.gd`**, the design §10 integration test:
  - the shack, a weekday, the stub pass at 5 min, from 11:00 to 15:30
  - check the arrivals between 11:30 and 13:30 (8–16) for 3 seeds
  - at 15:30 nobody is left, and `ate + left_patience + walked_out + no_dish + closed_out + turned_away + stuck == arrived`, with `stuck == 0`
  - **The watchdog:** after every 50 ticks, no group's `age_min` exceeds 120
  - the same seed twice gives equal `stats.to_dict()`
- Run it and the full suite. The test must stay under 20 s; use a quick tick helper.

## Check and commit
- Full suite, then `run_lint`. Everything must pass. Files stay under 400 lines.
- Write `docs/handoff/reports/P04b.md`: what you built, the decisions, the numbers the lunch test saw (arrivals, ate, walkouts per seed), and anything P04c (the view) needs to know.
