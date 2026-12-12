# M1-11 · Kitchen v1, the pass and servers: design (binding for the packets)
Card: `docs/tasks/M1_vertical_slice.md` § M1-11. Read: GDD §9.3 and §9.4, CONTENT §5, §6 and §7, TECH §4.5, D16. Builds on the designs of M1-06 (jobs), M1-08 (machines) and M1-10 (customers).

This is the **manual rung**: cooks, porters and servers walk. There are no kitchen belts until M2-04 and M2-08.

## 1. What exists already
- **Machines (M1-08):**
  - `MachineSystem` registers every `MachineDef` with a recipe group, so the shack's `rice_cooker` (1×1, `cook_shari`: 2 rice + 1 rice_vinegar → 10 shari, 40 min), `nigiri_station` and `maki_station` (2×1, groups `nigiri`/`maki`, 1.5 and 2 min, **no recipes in `recipes.json`**) are machines with INPUT and OUTPUT buffers.
  - `pick_recipe` is the first runnable recipe by id. The design kept it a method of its own so that M1-11 could replace it.
  - Operate jobs (`Job.OPERATE`, role `processor`: only the Owner) and feed hauls (`to_role: "input"`; sources are STORE, OUTPUT and LOOSE, so the import hatch and the fridge feed stations, after P03b-2).
- **Customers (M1-10):**
  - `RestaurantState.tickets` (open, oldest first; `Ticket`: id, dish, group, member, tick)
  - `CustomerFlow.oldest_ticket(r, dish)`, `CustomerFlow.serve(world, map_id, ticket_id, quality, freshness)`, `r.sold_out`, `r.stub_pass` (debug), `RestaurantState.price_of`, `RestaurantStats`
  - the seats (`CustomerSeating`, `Seat.approach`)
- **Jobs:** `Job.COOK` (role `cook`), `SERVE` and `CLEAR` (role `server`) and `WASH` (role `dishwasher`) exist as kinds, but nothing posts them. The Owner has every role. Hire candidates include Aiko (cook, shack), Sora (server, shack) and Kai (dishwasher, shack).
- **Items:**
  - `ItemDef.hold_hours` (shari: 3) is read but **nothing applies it**.
  - Spoilage at freshness 0 turns a stack into `spoiled_item` (compost) where it lies (`Freshness.decay_buffer`).
  - Storage filters: `ItemBuffer.filters` (empty = everything).
  - The import hatch has a `returns` buffer (role INPUT) that the docks carry back to the farm (M1-17).
- **Layout of the shack:**
  - fridge (1, 1), rice_cooker (7, 1), nigiri (8, 1), maki (10, 1), waste_bin (12, 1), wash_station (13, 1)
  - pass (8, 3), 3×1: cooks put plates on from y 2, servers take them from y 4
  - counter (2, 5), table_2 (9, 7), import hatch (2, 0)
- **View:** `HeldItemModels.PLATE_MODELS` (salmon_nigiri) and `BeanAnimator.CARRY_PLATE`.

## 2. Data
- **`data/dishes.json`:** remove `tamago_nigiri` (card: it moves to K1). `research.json` is empty and ids are lower_snake_case, so `"unlock": "K1"` can't validate. Its ingredients are out of date as well: CONTENT §7 now makes it from a tamago slice (mixer → oven). M3 brings it back with the research tree and that chain; its CONTENT §7 row stays, marked K1. The M1 menu is salmon_nigiri and kappa_maki. Update the tests that list the dishes.
- **`data/machines.json`:**
  - The three kitchen stations get `"operator_role": "cook"`.
  - The rice cooker gets `"operator_minutes": 2`: the cook loads it for 2 minutes, then it runs the remaining 38 minutes alone.
- **`MachineDef`** reads two new optional fields:
  - `operator_role` (default `processor`; one of the staff roles)
  - `operator_minutes` (default = `minutes`; 0 < it ≤ `minutes`)
- **New balance section `kitchen`** → `KitchenTuning`:

  | Key | Value | Meaning |
  |---|---|---|
  | `pass_slots` | 6 | CONTENT §5 (the pass building can carry its own later) |
  | `start_clean_plates` | 24 | Clean plates a restaurant starts with |
  | `wash_minutes_per_plate` | 0.5 | CONTENT §5 |
  | `wash_batch` | 6 | Plates one wash job washes |
  | `clear_batch` | 4 | Dirty plates one clear trip carries |
  | `station_stock_units` | 10 | Feed a station input up to this many units of each ingredient its menu dishes use |
  | `shari_target` | 20 | The rice cooker runs while the shari on the map is below this |
  | `prep_lead_minutes` | 60 | It also needs the restaurant open, or opening within this many minutes |
  | `pass_stale_minutes` | 15 | CONTENT §6: a plate drops one freshness step |
  | `pass_waste_minutes` | 45 | CONTENT §6: the plate goes to the waste bin |
  | `cook_skill_quality_step` | 0.05 | Quality per skill level above 1 |
  | `station_tier_quality` | 1.0 | Equipment tier factor of a tier-1 station |
  | `waste_bin_crates` | 2 | The waste bin's buffer |

- **CONTENT §5:** add a "Kitchen numbers (M1-11)" table with these values.

## 3. State
- **`Plate`** (`src/sim/restaurant/kitchen/plate.gd`): `dish`, `grade` (the lowest effective ingredient grade), `freshness` (the lowest freshness of the *decaying* ingredients; hold-only items such as shari don't count), `quality` (0..1, §5), `price_mult` (the grade's multiplier), `made_tick`, `ticket` (0 until a server takes it), and `stale: bool`.
- **`RestaurantState` gains:**
  - `pass_plates: Array[Plate]` (at most `pass_slots`)
  - `clean_plates: int` (starts at `start_clean_plates`; old saves load it)
  - `dirty_at_seats: Dictionary` (seating structure id → count), `dirty_at_wash: int`
  - `ticket_minutes: Array[float]` (order → served, the latest 200, for the metric)
  - `wasted: Dictionary` (`plates`, `shari` and `other` → units)
  - `alerts: Array[StringName]` (the active kitchen alerts, §8)
- **`Ticket`** gains `taken: bool`, set when a server takes a plate for it.
- **`StaffMember`** gains `plate: Plate` (null when it carries none), saved. A member carries either a crate (`carry`) or a plate, never both.

## 4. Demand and the stations (`src/sim/restaurant/kitchen/`)
- **Demand (TECH §4.5):** `KitchenDemand.of(r) -> Dictionary` (dish → int) = open tickets that are not `taken`, minus plates on the pass with no ticket, minus the plates being made right now (stations with a COOK job in progress for that dish). Ties are broken by dish id everywhere.
- **Dish recipes:**
  - An assembler station (a machine whose `recipe_group` equals some `DishDef.station`) makes the menu dishes of its group.
  - `KitchenRecipes.for_station(world, r, m) -> Array[RecipeDef]` builds one RecipeDef per menu dish of that station: id = the dish id, inputs = the dish ingredients, outputs empty.
  - These recipes are built in memory and cached by restaurant menu revision. They are not content, so the validator never sees them.
  - `MachineSystem.pick_recipe` asks a **recipe chooser**: the kitchen registers one for assembler stations; every other machine keeps the default. The chooser is a static `Callable` looked up by machine id (or simply a branch: `KitchenStations.is_assembler(world, m)`).
- **Assembler rule:** the chosen dish is the highest-demand dish (demand > 0) whose inputs are in the station's INPUT, given a clean plate and a free pass slot (counting plates on the way). No demand means the station is IDLE: plates are made to order, never ahead.
- **COOK jobs** replace OPERATE for machines with `operator_role == cook`, posted by the same `_scan_machines`. The kind comes from the def: `operator_role` cook → `Job.COOK`, else `Job.OPERATE`.
  - **An assembler's cook job has two legs:**
    - Leg 0, at the station, `minutes` of work: take the inputs and a clean plate, and make the `Plate` (§5).
    - Leg 1: carry it to the pass. Goal = the pass's work tiles; drop = append to `pass_plates`.
    - If the pass is full on arrival, the plate goes into the first free slot within the next 2 minutes; otherwise it's wasted (`wasted.plates`).
  - **The rice cooker's cook job** works `operator_minutes`: it takes the inputs, and the machine runs the rest (`minutes − operator_minutes`) unattended through `progress_min`, status WORKING, and then puts the shari into its OUTPUT. This is a general MachineSystem feature: any machine with `operator_minutes < minutes`.
  - **Rice cooker rule:** a cook job is posted only while the shari units on the restaurant map (all buffers) < `shari_target`, and the restaurant is open or opens within `prep_lead_minutes`.
- **Feed hauls for stations:** for each ingredient that a menu dish of the station uses (sorted by item id), feed while the input holds fewer than `station_stock_units`. Sources come from the P03b-2 rule: the hatch, the fridge, and the rice cooker's OUTPUT for shari. This replaces the "first recipe ×2" rule for assemblers only.

## 5. Quality and freshness
- **Ingredient grade:** the lowest `Freshness.effective_grade` of the consumed stacks. **Freshness:** the lowest freshness over the consumed stacks of decaying items (seafood, produce).
- **`quality = clamp(grade_mult × station_tier_quality × (1 + cook_skill_quality_step × (skill − 1)) / 1.35, 0, 1)`**, where grade_mult is the `BalanceDef.grade_multipliers` value of the plate grade (C 0.8, B 1.0, A 1.15, S 1.35).
- **`price_mult`** = the grade multiplier. `CustomerFlow.serve` gains an optional `price_mult: float = 1.0`, stored on the Customer. The pay becomes `roundi(price_of(dish) × price_mult)` (M1-10 extension).
- **Raw dishes** (tag `raw`) can't be made from stacks under `freshness_raw_min` (40): those stacks don't count as inputs for them (`Freshness.can_serve_raw`).
- **Hold-only items** (`hold_hours > 0`, decay none): apply the hold in `Freshness.loss_per_minute`. The loss is `100 / (hold_hours × 60)` per minute in any climate, so shari reaches 0 after 3 hours and spoils into compost through the existing path. That freshness never enters plate freshness (see above). Count spoiled shari in `wasted.shari` from the `items_spoiled` events of the restaurant map.

## 6. The pass and servers
- **Pass timeouts** (each tick, by plate age): at `pass_stale_minutes` a plate drops one freshness step (≥ 70 → 69, 40–69 → 39) and `stale = true`. At `pass_waste_minutes` it's removed, and `wasted.plates += 1`. A wasted plate costs no clean plate back: it goes to the waste bin, and its plate counts as dirty at the wash station (`dirty_at_wash += 1`).
- **SERVE jobs** (role server), posted per plate on the pass that has no ticket and whose dish has an open, untaken ticket of a seated WAITING member (the oldest ticket):
  - Leg 0 at the pass (work tiles on the server side): take the plate and set the ticket `taken`. If the plate is gone, the job ends.
  - Leg 1: walk to the member's seat approach tile, then `CustomerFlow.serve(world, map, ticket, plate.quality, plate.freshness, plate.price_mult)`.
    - If that returns false (the group left), put the plate back on the pass if there's room, else it's wasted.
    - Never lose a plate.
  - `ticket_minutes` gets (now − ticket.tick).
- **CLEAR jobs** (role server): when a group leaves after eating, its served plates go to `dirty_at_seats[structure]`. A clear job carries up to `clear_batch` dirty plates from that seating structure to the wash station (`dirty_at_wash`).
- **WASH jobs** (role dishwasher): while `dirty_at_wash > 0`, wash up to `wash_batch` plates for `wash_minutes_per_plate` each, then `clean_plates += n`.
- **The Owner does all of these.** Priorities in `staff.job_priority`: cook 55, serve 65, clear 35, wash 35. The jobs need staff on the restaurant map; restaurant shifts already exist (M1-06).
- **The stub pass** (M1-10) stays a debug tool. When `r.stub_pass` is set, SERVE jobs aren't posted.

## 7. Sold out
- Every `staff.scan_interval_ticks` ticks, a menu dish is **sold out** when some ingredient is unavailable on the restaurant's map: no units in any buffer of the map, and no machine on the map has a recipe that makes it from inputs that are all on the map (one level deep, so shari from rice + vinegar counts).
- `r.sold_out` = those dishes, sorted. Push `dish_sold_out` / `dish_back` on changes.
- M1-10's ordering already skips sold-out dishes and applies the penalty.

## 8. Waste bin and alerts
- **The waste bin** gets an ItemBuffer (STORE, filters `[compost]`, `waste_bin_crates`) through a small `KitchenSystem`-owned holder or the existing StorageSystem: the waste bin def gets `"kind": "waste"`, and the storage code learns that kind.
- **Compost goes there:**
  - Machines eject compost from their INPUT and OUTPUT to a loose pile at their origin (M1-08 machines spoil like any buffer).
  - The generic haul (P02d) **prefers a STORE whose filter lists the item**, then any STORE. This is a general rule and keeps compost out of the fridge.
- **Each scan,** whole compost crates move from the waste bin into the import hatch's `returns` buffer (`DockSystem.hatch_returns`) while it has room. The docks carry them to the farm.
- **Alerts** (events with `{map, alert}` on change, plus the list in `r.alerts`): `no_clean_plates` (a station has demand but no clean plate), `pass_full`, `no_cook` (an assembler has demand and an unreserved cook job for 10 minutes), `no_server` (the same for serve jobs).

## 9. Fast-forward
- The kitchen runs in the 1-minute sub-steps of M1-10's restaurant FF. **`world.tick` doesn't move inside those sub-steps**, so restaurant timers count minutes themselves: `Plate.age_min`, the group's `wait_min` for ticket time and the stub pass, never `world.tick − made_tick`.
- **The problem with the M1-06 staff FF:**
  - `StaffSystem.fast_forward` (JOBS 1000) runs before `RestaurantSystem.fast_forward` (1100).
  - `StaffFastForward.run` scans the board once and does every member's jobs at the start of the 30-minute step.
  - So a ticket ordered in a step's sub-steps would be cooked one step later and served two steps later. That's 30–60 minutes, against a 45-minute serve limit.
- **So restaurant staff work inside the sub-steps:**
  - `StaffFastForward.run` still handles shifts and transfers for everyone, but skips the work loop of members whose map is a restaurant map.
  - Each restaurant sub-step, after `KitchenPass.step` and `CustomerFlow.step`:
    - `JobProducers` scans that map only (a `scan_map` helper)
    - each on-shift member on the map takes jobs with a budget of `1 × ff_efficiency` minutes
    - a job that costs more than the budget is still done, and its excess becomes the member's `ff_debt_min` (saved; 0 by default). A member with debt pays it from later budgets before it takes the next job.
  - The two-leg cook, serve and clear jobs finish both legs in one go (`StaffFastForward.do_job` already does).
- FF income vs live income (TECH §7, 75–100%) is M1-15's acceptance. M1-11 makes sure FF serves customers at a plausible rate, with a test that 2 hours of FF at lunch serve at least half the plates live play serves.

## Changes made while writing P05b
- **Plate age:** `Plate.age_min` (saved), advanced by the restaurant step. Pass timeouts use it.
- **A full pass:** a plate that finds the pass full on arrival is wasted (`wasted.plates += 1`, `dirty_at_wash += 1`). The assembler rule counts plates on the way, so this is rare. It replaces the 2-minute grace of §4.
- **One cook job per station:** the dish is chosen when the job is posted (`payload.dish`) and checked again at leg 0. If it can't be made any more, the best dish now is made; otherwise the job fails.

## 10. Tests (acceptance)
- **50 orders** from a stocked hatch (salmon_portion 40, shari via the rice cooker from rice 20 + vinegar 10, cucumber and nori 20), the Owner plus 1 cook and 1 server, starting weekday 11:00:
  - the first 50 tickets are served
  - the ingredient totals drop by exactly the dish ingredients of the served plates, plus the plates in progress or wasted
  - each plate's quality follows §5 for chosen grades
- **Waste:**
  - shari left for 3 h 10 min is gone and `wasted.shari` counts it
  - a plate left on the pass for 15 minutes is stale (one step), and for 45 minutes it's wasted and counted
- **Sold out:** with no cucumber on the map, kappa_maki is sold out, customers who wanted it pick another dish, and their satisfaction carries the penalty (M1-10).
- **Ticket time:** with 1 cook and 1 server (no Owner on the map), the mean `ticket_minutes` from 11:30 to 13:30 is under 15.
- **Plates:**
  - 0 clean plates raises `no_clean_plates`, and the stations stop
  - washing brings them back
  - no plate is ever lost: clean + dirty + on the pass + carried + at customers is constant, except that wasted plates move to dirty
- **Save/load** in the middle of a rush gives the same hash.

## Packet plan
- **P05a:** data and state:
  - remove `tamago_nigiri` (design §2); `MachineDef.operator_role`/`operator_minutes`; `KitchenTuning`; Plate and the RestaurantState kitchen fields with save; `Ticket.taken`; `StaffMember.plate`
  - shari hold in `Freshness`; compost eject from machines; the waste bin buffer and the hatch returns; filtered-storage preference in the generic haul
  - `KitchenDemand` and sold out, with their tests
- **P05b:** stations:
  - dish recipes, demand-driven choice, COOK jobs (kind from `operator_role`), `operator_minutes` with unattended progress
  - the shari target rule, station feed hauls, plate making and quality, the cook carry to the pass, pass timeouts, with tests
- **P05c:** servers:
  - SERVE, CLEAR and WASH jobs, `price_mult` in serve and pay, alerts, FF, the acceptance tests
- **P05d:** the view:
  - plates on the pass, plates carried (CARRY_PLATE with the dish model), dirty plates at seats, station status icons (reuse MachineView's icons over kitchen stations)
  - steam on the rice cooker while WORKING
  - a `kitchen_rush` scenario; the orchestrator takes the screenshots
