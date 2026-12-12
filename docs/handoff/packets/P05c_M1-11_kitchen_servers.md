# P05c · M1-11 · Servers, clearing, washing, alerts, fast-forward and the acceptance tests
Branch: `task/M1-11-kitchen`, after P05b. Size: L.
Design: `docs/handoff/design/M1-11_kitchen.md`. It is binding, including its "Changes made while writing P05b" and §9 (FF). This packet is §6, §8 (alerts), §9 and §10. Read the reports of P05a and P05b first (`docs/handoff/reports/P05a.md`, `P05b.md`) for the names they actually used.

## Goal
- Servers take plates from the pass to the seated guests, clear the dirty plates, and the dishwasher washes them.
- The kitchen raises alerts.
- Fast-forward runs the restaurant staff inside the restaurant's sub-steps.
- The M1-11 acceptance tests pass.

Write the tests first. Commit after each step.

## Verified facts
- **Jobs:**
  - `Job.ROLE_FOR`: serve and clear → `server`, wash → `dishwasher`, cook → `cook`. The Owner counts as every role.
  - `Job.key()` = kind|map|target|cell|payload `item`
  - `JobProducers.scan(world, board, tuning)` loops `world.map_ids()` through `_scan_map(world, board, tuning, map_id, ...)` (`src/sim/staff/job_producers.gd` ~36 and ~47); `_post(...)` posts
  - two-leg jobs return `JobWork.CONTINUE` from leg 0 (P05b's `JobWork.has_drop_leg` and the leg-aware `work_minutes`)
- **Staff FF** (`src/sim/staff/staff_fast_forward.gd`):
  - `run` scans once and then, per member: transfers, shifts, `drop_current_job` and `work_loop(world, system, m, tuning, dt_min, summary)`
  - `work_loop` takes jobs while `job_cost <= budget` (`dt_min × livestock.ff_efficiency`, 0.85) up to `staff.ff_jobs_per_step` (6)
  - `do_job` runs leg 0 and then leg 1
- **Restaurant (M1-10):**
  - `CustomerFlow.serve(world, map_id, ticket_id, quality, freshness) -> bool`; false when the ticket is unknown (the group walked out: `CustomerStates.cancel_tickets`)
  - `CustomerStates.enter_leaving` clears `g.seat_structure` and `g.seat_indexes`, then scores
  - `CustomerStates.pay` sums `r.price_of(world, dish)` per served member
  - `CustomerSeating.seats_of(world, structure)[index].approach` gives the approach tiles of a seat
  - `RestaurantSystem.fast_forward` runs 1-minute sub-steps with their own minute; `world.tick` doesn't move inside them
- **Kitchen (P05a, P05b):** `r.pass_plates`, `clean_plates`, `dirty_at_seats` (structure id → int), `dirty_at_wash`, `ticket_minutes`, `wasted`, `alerts`; `Ticket.taken`; `StaffMember.plate`; `KitchenDemand`; `KitchenStations`; `KitchenPass.step`.
- **Priorities** are already in the data (P05b): serve 65, clear 35, wash 35.

## Step 1: serving. Commit message `M1-11: servers carry plates to the guests`
- **SERVE jobs** (`JobProducers`, restaurant maps only; none while `r.stub_pass` is set):
  - For each plate on the pass with `ticket == 0`, in pass order, find the oldest open ticket that isn't taken and has the plate's dish and a member whose group is WAITING. Post one SERVE job per such ticket: target = the pass structure, cell = its origin, payload `{"ticket": id, "dish": dish}`.
  - Each plate matches at most one ticket per scan.
  - **`Job.key()`** must tell serve jobs apart: append the payload `ticket` when it's there. Check that no saved key or test depends on the old form.
- **Leg 0**, at the pass (`JobWork.goals` → the pass's work tiles, nearest first), work = the haul time:
  - Take the oldest plate of the dish with `ticket == 0` from `pass_plates` into `member.plate`, and set `plate.ticket` and `Ticket.taken = true`.
  - If there's no such plate, the job fails ("Plate gone").
  - Then `CONTINUE`.
- **Leg 1:**
  - Goals = the approach tiles of the member's seat (group → `seat_structure`, `seat_indexes[member]`). If the group is gone, go back to the pass.
  - Work = the haul time.
  - Finish: `CustomerFlow.serve(world, map, ticket, plate.quality, plate.freshness, plate.price_mult)`. True → the plate is at the guest, and `member.plate = null`.
  - False → the plate goes back on the pass with `ticket = 0` if there's room, else it's wasted (`wasted.plates`, `dirty_at_wash`). Never lose a plate.
- **`CustomerFlow.serve`** gains `price_mult: float = 1.0`, stored on `Customer.price_mult` (saved, default 1.0).
  - `CustomerStates.pay` uses `roundi(price_of × price_mult)`.
  - Serve appends the group's `wait_min` (the time since the order) to `r.ticket_minutes`, capped at 200 (newest last).
- **Tests** (`tests/sim/test_kitchen_servers.gd`):
  - the Owner alone serves a seated group's salmon_nigiri: ticket served, coins = roundi(240 × price_mult), `ticket_minutes` has one entry
  - a group that walks out while its plate is carried: the plate is back on the pass with ticket 0
  - no SERVE job while the stub pass is set

## Step 2: clearing and washing. Commit message `M1-11: clearing and washing plates`
- **Dirty at seats:** in `CustomerStates.enter_leaving`, before the seat fields are cleared, `r.dirty_at_seats[structure] += ` the served members. Every reason counts, a walkout too.
- **CLEAR jobs** (role server): one per seating structure with dirty plates (target = that structure).
  - Leg 0: take `min(clear_batch, dirty)` into `StaffMember.dirty_plates: int` (new, saved, 0 by default). A member carries a crate, a plate or dirty plates, never two of them.
  - Leg 1: at the wash station (the structure of kind `wash`), `dirty_at_wash += n`.
- **WASH jobs** (role dishwasher): one per restaurant while `dirty_at_wash > 0`, at the wash station.
  - The work is `min(wash_batch, dirty_at_wash) × wash_minutes_per_plate`, fixed when the member arrives (store n in the payload or on the member).
  - Finish: `dirty_at_wash -= n`, `clean_plates += n`.
- **Losing a job:** a member that loses its job while carrying dirty plates drops them at the wash station (`dirty_at_wash`). Handle every place that drops `carry` and `plate`.
- **Plate count invariant** (a helper `KitchenPlates.total(world, r)` for the tests): clean + dirty_at_seats + dirty_at_wash + plates on the pass + plates carried (`plate`, `dirty_plates`) + plates at guests (served members of the groups still in the restaurant) == `start_clean_plates`.
- **Tests:**
  - after one served group leaves, 1 dirty plate at its seats; a clear job moves it to the wash, and a wash job brings `clean_plates` back
  - the invariant holds every tick through a 1-hour lunch with the Owner, a cook and a server

## Step 3: alerts. Commit message `M1-11: kitchen alerts`
- Every `staff.scan_interval_ticks` (and at the end of each FF step), work out the active alerts of each restaurant, sorted:
  - `no_clean_plates`: a station has demand and `clean_plates == 0`
  - `pass_full`: `pass_plates.size() >= pass_slots`
  - `no_cook`: an assembler has demand and its COOK job has been posted and unreserved for 10 minutes
  - `no_server`: the same for a SERVE job
- Count the "unreserved for 10 minutes" in minutes the restaurant step advances (`Job.payload` or a dictionary on the restaurant, not saved ticks), so FF counts too.
- On a change, push `kitchen_alert` (`{map, alert}`) for a new alert and `kitchen_alert_cleared` for a gone one, and set `r.alerts`.
- **Tests:** each alert raised and cleared once, with its events.

## Step 4: fast-forward. Commit message `M1-11: restaurant staff work inside the restaurant fast-forward`
Design §9 says how:
- **`StaffFastForward.run`** keeps shifts and transfers for everyone, but skips `drop_current_job` and `work_loop` for members on a restaurant map (`RestaurantSystem.peek(world, m.map_id) != null`).
- **`RestaurantSystem.fast_forward`,** each 1-minute sub-step after `KitchenPass.step` and `CustomerFlow.step`:
  - `JobProducers.scan_map(world, board, tuning, map_id)` (public; it wraps `_scan_map`)
  - then, for each on-shift member on the map, a work slot through a new `StaffFastForward.work_slot(world, staff, m, tuning, 1.0)`
- **The work slot:**
  - budget = `1 × ff_efficiency − m.ff_debt_min`
  - while the budget is > 0 and it has done fewer than `ff_jobs_per_step` jobs: take `next_job` without the budget filter, do it (both legs), and subtract its cost
  - a budget below 0 becomes `m.ff_debt_min` (saved, 0 by default)
- Before the first sub-step, drop the current jobs of the restaurant members once (`drop_current_job`: plates go on the pass or get wasted, dirty plates go to the wash).
- **Tests** (`tests/integration/test_kitchen_ff.gd`):
  - 2 hours of FF from weekday 11:30 in a stocked shack with the Owner, a cook and a server serve at least half the plates that live play serves in the same 2 hours (same seed), and more than 0
  - the plate invariant holds after FF
  - a save in the middle of an FF lunch loads with the same hash

## Step 5: acceptance. Commit message `M1-11: kitchen acceptance tests`
`tests/integration/test_kitchen_acceptance.gd`, with the setups of design §10. The shack has a stocked hatch (salmon_portion 40, rice 20, rice_vinegar 10, cucumber 20, nori_sheet 20). The Owner, Aiko (cook) and Sora (server) are on the map, and the clock starts at weekday 11:00. Customers come from the M1-10 arrivals; turn off the stub pass.
- **50 orders:**
  - the first 50 tickets are served (raise `arrival_scale` with `debug_set_arrivals` if lunch alone doesn't bring 50)
  - the ingredient totals drop by exactly the ingredients of the plates made: served + on the pass + carried + wasted
- **Quality:** a plate from grade A salmon made by Aiko (skill 2) has quality `clamp(1.15 × 1.05 / 1.35)`
- **Waste:**
  - shari left 3 h 10 min → gone and counted (it can reuse the P05a test)
  - a plate left 15 min → stale; 45 min → wasted and counted
- **Sold out:** no cucumber → kappa_maki sold out; guests who drew it picked another dish (`first_pick_sold_out`) and their score carries the penalty
- **Ticket time:** Aiko and Sora without the Owner (send the Owner to the farm with the M1-06 transfer) → the mean of `ticket_minutes` from 11:30 to 13:30 is < 15
- **Plates:** 0 clean plates → `no_clean_plates` and the stations stop; washing brings them back; the invariant holds
- **Save/load** at 12:15 → the same hash as the unbroken run at 13:00

If a number can't be met (ticket time, 50 served), don't loosen the test on your own: report the measured values and the reason, and stop.

## Check and commit
- Full suite, then `run_lint`. Everything must pass. Files stay under 400 lines, with tabs.
- Write `docs/handoff/reports/P05c.md`, with the measured numbers: mean ticket minutes, plates served in live vs FF, and waste.
