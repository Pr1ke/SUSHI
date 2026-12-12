# P05b · M1-11 · Stations: dishes to order, cook jobs, the rice cooker, the pass
Branch: `task/M1-11-kitchen`, after P05a. Size: L.
Design: `docs/handoff/design/M1-11_kitchen.md`. It is binding, except for the changes this packet lists under "Design changes". This packet is §4, §5 (plates) and §6 (pass timeouts). Read P05a's report first (`docs/handoff/reports/P05a.md`) for the names P05a actually used.

## Goal
- Kitchen stations make the dishes customers ordered. Plates are made to order, never ahead.
- The rice cooker keeps shari stocked.
- Cooks carry each plate to the pass.
- Plates on the pass go stale, then get wasted.

Servers are **not** in this packet (that's P05c). The tests here serve plates with `CustomerFlow.serve` directly, or only check the pass.

Write the tests first. Commit after each step.

## Verified facts
- **Machines** (`src/sim/machines/machine_system.gd`):
  - `pick_recipe(world, m)`: the first recipe of the group with inputs present
  - `first_recipe` (feed planning), `can_run(world, m, r)`, `can_run_now(world, id)`, `operate(world, id)` (can_run_now, then `run_batch`)
  - `run_batch(world, m, r)` takes the inputs, keeps the lowest grade and freshness, `m.output.add`s the outputs, resets `recipe_id`/`progress_min`, and pushes `machine_batch_done`
  - `_step` and `_fast_forward` return early for `needs_operator` machines; the operate job runs the batch
  - `MachineState`: `recipe_id`, `progress_min`, `status`, `batches`, `input`, `output`
  - `MachineRules.status` / `operator_working` / `operate_job_open` look at `Job.OPERATE` only
- **Jobs:**
  - `JobProducers._scan_machines` (`src/sim/staff/job_producers.gd` ~139) posts `Job.OPERATE` for every machine that needs an operator and `can_run_now == ""`
  - `_scan_feed` feeds the inputs of `first_recipe` up to 2× qty from `_feed_source` (STORE, OUTPUT or LOOSE, nearest)
  - `_post(world, board, tuning, kind, map, target, cell, payload)`. `Job.key()` is kind|map|target|cell|payload item, so there is one job per station as long as the payload has no `item`.
  - `Job.ROLE_FOR` maps kinds to roles; check that `COOK` → `cook`
- **Job work** (`src/sim/staff/job_work.gd`):
  - `check`, `finish` (OPERATE → `machines.operate`; HAUL → `_haul` with leg 0 returning `CONTINUE`), `goals(world, job, grid, from, leg)`, `work_minutes(world, job, tuning)` (OPERATE = the def's `minutes`)
- **Legs:**
  - Live: `StaffMovement.arrive` sets `work_left_min = JobWork.work_minutes(...)` for **each** leg. Today that's right only for haul, whose tuning value is per leg.
  - `StaffMovement.finish` handles `CONTINUE` (leg 1, a new path).
  - FF: `StaffFastForward.job_cost` adds the second leg only for `Job.HAUL`; `do_job` runs leg 0 and then leg 1.
- **Staff:** `StaffMember.skill` (1..5), `StaffMember.plate` (P05a), `StaffTuning.PRIORITY_KEYS` and `balance.staff.job_priority` (`"operate": 45`).
- **Items:**
  - `ItemBuffer.count(item, min_grade, min_fresh, b)` and `take(item, max_qty, min_grade, min_fresh, ...)` filter by freshness
  - `Freshness.effective_grade(stack, b)`, `Freshness.can_serve_raw(stack, b)`, `balance.freshness_raw_min` (40), `balance.grade_multipliers` (C 0.8, B 1.0, A 1.15, S 1.35)
  - `ItemDef.decay` (`"none"` for hold-only items such as shari)
- **Dishes:** `DishDef`: `ingredients: Array[ItemAmount]`, `station` (`nigiri`/`maki` = the station's `recipe_group`), `has_tag(&"raw")`, `base_price`. `world.content.dish(id)`. `RestaurantState.menu` lists the dish ids.
- **Shack data:**
  - `rice_cooker` (`cook_shari`: 2 rice + 1 rice_vinegar → 10 shari, 40 min); `nigiri_station` 1.5 min; `maki_station` 2 min
  - stations default to `input_crates` 4
  - the pass is the structure of kind `pass` (3×1 at (8, 3))
- **Restaurant (M1-10):**
  - `RestaurantSystem.tick` runs `CustomerFlow.step(world, system, r, dt, minute)` per restaurant
  - `fast_forward` runs it in 1-minute sub-steps, each with its own minute of day. **`world.tick` doesn't move inside those sub-steps**, so anything timed in the restaurant must count minutes itself, not ticks.
  - `RestaurantHours.is_open(hours, minute)`

## Design changes (already recorded at the end of the design doc)
- **Plate age:** `Plate.age_min: float` (saved; add it if P05a didn't) is advanced by the restaurant step. Pass timeouts use `age_min`, not `made_tick`, because of the FF sub-steps.
- **A full pass:** a plate that finds the pass full on arrival is wasted (`wasted.plates += 1`, `dirty_at_wash += 1`, alert `pass_full` in P05c). The assembler rule counts plates on the way, so this is rare. This replaces the 2-minute grace.
- **One cook job per station.** The dish is chosen when the job is posted (`payload.dish`) and checked again at leg 0; if it can't be made any more, the best dish now is made, else the job fails.

## Step 1: cook jobs and unattended batches. Commit message `M1-11: cook jobs and unattended machine batches`
- **Kind from the def:** `_scan_machines` posts `Job.COOK` for machines whose def has `operator_role == &"cook"`, else `Job.OPERATE`.
  - Add `cook` to `StaffTuning.PRIORITY_KEYS`, and `"cook": 55` to `job_priority` in `data/balance.json` and the content_min fixture.
  - Also add P05c's `"serve": 65, "clear": 35, "wash": 35` now, so the data lives in one place.
- **Everything that knows OPERATE** treats COOK the same: `JobWork.check`/`finish`/`work_minutes`, and `MachineRules.operator_working`/`operate_job_open`. A small `JobWork.is_operate_kind(kind)` helper keeps it in one place.
- **Unattended batches** (any machine with `operator_minutes < minutes`):
  - The operator job works `operator_minutes`. Its finish calls `MachineSystem.start_batch(world, m, r)`: it takes the inputs now and keeps their lowest grade and freshness on the machine (`MachineState.batch_grade`, `batch_freshness`, saved), sets `recipe_id = r.id` and `progress_min = operator_minutes`, and status WORKING.
  - `_step` and `_fast_forward` then advance a machine with a `recipe_id`, operator or not. At `minutes` they put the outputs (`ItemStack.of(item, qty, batch_grade, batch_freshness)`), push `machine_batch_done`, and reset.
  - `can_run_now` returns `"Busy"` while a batch is under way, so no second job is posted.
  - `run_batch` keeps its behaviour for the other machines. Share the output part between the two paths.
- **Tests** (`tests/sim/test_machines.gd` or a new `test_unattended_batch.gd`):
  - the rice cooker's cook job lasts 2 minutes, then the machine is WORKING alone and puts 10 shari out 38 minutes later
  - no second job while it runs
  - FF of 60 minutes after the start finishes it
  - an OPERATE machine (rice mill) is unchanged

## Step 2: dish recipes and the demand-driven choice. Commit message `M1-11: stations make the dishes in demand`
- **`src/sim/restaurant/kitchen/kitchen_stations.gd`** (`class_name KitchenStations`, static):
  - `is_assembler(world, m)`: some `DishDef.station` equals the machine's `recipe_group`
  - `restaurant_of(world, m) -> RestaurantState` (`RestaurantSystem.peek(world, m.map_id)`, null off restaurant maps)
  - `recipes_for(world, r, m) -> Array[RecipeDef]`: one in-memory RecipeDef per menu dish of the station's group (id = dish id, inputs = ingredients, no outputs, `minutes` = the station's), sorted by id, cached per restaurant menu (a Dictionary keyed by map id + the menu joined)
  - `has_dish_inputs(world, m, dish) -> bool`: every ingredient has `qty` units in the input; for a `raw` dish, decaying ingredients count only stacks with freshness ≥ `freshness_raw_min` (`count(item, 0, raw_min, b)`)
  - `pick_dish(world, r, m) -> StringName`: the dish of this station with the highest `KitchenDemand.of(world, r)` (demand > 0) whose inputs are there, given `r.clean_plates > 0` and a free pass slot (`pass_plates.size()` + plates being carried to this restaurant's pass < `pass_slots`). Ties go by dish id. Empty when none.
- **`KitchenDemand.of`** also subtracts the COOK jobs on the board for each `payload.dish`, posted or reserved (the plates in progress, design §4). Change its signature to `of(world, r)` if it was `of(r)`, and fix the callers and tests.
- **`MachineSystem.pick_recipe`:** for assemblers, the recipe of `KitchenStations.pick_dish` (null when it's empty). `first_recipe` isn't used for assemblers any more (see step 4). An assembler's `_step` never runs a batch by itself; only the cook job makes plates (step 3).
- **`_scan_machines`** posts the COOK job of an assembler with `payload {"dish": <pick_dish>}`. The rice cooker's job is posted only when `KitchenStations.wants_shari(world, m)`:
  - shari units on the restaurant map (every buffer, `Inventory.buffers_on`) < `kitchen.shari_target`
  - and the restaurant is open now or opens within `kitchen.prep_lead_minutes`; use `RestaurantHours` with the clock's minute
- **Tests:**
  - with 2 salmon_nigiri tickets and 1 kappa_maki ticket and both stations stocked, the nigiri station's job says salmon_nigiri and the maki station's kappa_maki
  - no tickets means no cook job (IDLE)
  - 0 clean plates or a full pass means no job
  - salmon at freshness 30 doesn't count for salmon_nigiri
  - the rice cooker: no job with 20 shari on the map, or at 03:00 with the shack opening at 11:00; a job with 5 shari at 10:30

## Step 3: plates, the carry and the pass. Commit message `M1-11: plates made at stations and carried to the pass`
- **An assembler's COOK job has two legs:**
  - **Leg 0** at the station, the station's `minutes`. Finish → `KitchenStations.make_plate(world, r, m, member, dish)`:
    - take each ingredient (raw dishes: stacks ≥ raw_min only)
    - `r.clean_plates -= 1`
    - build the `Plate` (design §5): grade = the lowest `effective_grade` of the taken stacks; freshness = the lowest freshness over taken stacks of items whose decay isn't `none` (100 when there are none); `quality = clamp(grade_mult × station_tier_quality × (1 + cook_skill_quality_step × (skill − 1)) / 1.35, 0, 1)`; `price_mult` = grade_mult; `age_min = 0`
    - `member.plate = plate`
    - return `CONTINUE`
  - **Leg 1:**
    - `JobWork.goals` → the work tiles of the restaurant's pass structure (the side nearest the member)
    - work = the haul drop time (`work_minutes.haul`)
    - finish appends the plate to `r.pass_plates` and clears `member.plate`. If the pass is full, the plate is wasted (design changes).
- **`JobWork.work_minutes`** gains `leg: int = 0`: COOK leg 0 = the machine's `minutes` (or `operator_minutes`); COOK leg 1 = the haul time. `StaffMovement.arrive` passes `m.leg`. Haul is unchanged.
- **FF:** `StaffFastForward.job_cost` adds the second leg for every two-leg job, through a `JobWork.has_drop_leg(job)` helper (HAUL, and COOK on assemblers), not only for `Job.HAUL`.
- **No plate is ever lost:**
  - a member who loses its job while carrying a plate (shift end, job gone, `drop_current_job`) puts the plate on the pass if there's room, else it's wasted and counted
  - search for every place that drops `carry` and handle `plate` there too
- **Tests** (`tests/sim/test_kitchen_stations.gd`):
  - an Owner-only shack with 1 salmon_nigiri ticket ends with 1 plate on the pass, the inputs gone, and `clean_plates` down by 1
  - the plate's quality for a grade B input and skill 1 is 1.0/1.35, and grade A at skill 3 is clamp(1.15 × 1.1 / 1.35)
  - the plate's freshness ignores shari
  - a cook taken off mid-carry leaves the plate on the pass
  - FF of 10 minutes with 1 ticket puts the plate on the pass

## Step 4: station feeds and pass timeouts. Commit message `M1-11: station feed hauls and pass timeouts`
- **Feed hauls for assemblers** (`_scan_feed`): for each ingredient that a menu dish of the station uses (sorted by item id), feed while the input holds fewer than `kitchen.station_stock_units` units, from `_feed_source` (the hatch, the fridge, and the rice cooker's OUTPUT for shari). Other machines keep the first-recipe rule.
- **Pass timeouts:** `src/sim/restaurant/kitchen/kitchen_pass.gd` (`class_name KitchenPass`, static) `step(world, r, dt_min)`:
  - every plate's `age_min += dt`
  - at `pass_stale_minutes` (once) the freshness drops one step (≥ 70 → 69, 40–69 → 39, below 40 unchanged), and `stale = true`
  - at `pass_waste_minutes` the plate is removed (`wasted.plates += 1`, `dirty_at_wash += 1`)
  - `RestaurantSystem` calls it before `CustomerFlow.step`, in the tick and in every FF sub-step
- **Tests:**
  - an empty nigiri station gets feed hauls for salmon_portion and shari only (the nigiri dishes' ingredients); the maki station gets them for cucumber, nori_sheet and shari
  - the feed stops at 10 units
  - a plate at freshness 80 is 69 and stale after 15 minutes on the pass, and gone and counted after 45; the same through FF

## Check and commit
- Full suite, then `run_lint`. Everything must pass. Files stay under 400 lines (job_producers.gd and machine_system.gd are close: split helpers out, e.g. `machine_batches.gd`, rather than growing them), with tabs.
- Write `docs/handoff/reports/P05b.md`.
