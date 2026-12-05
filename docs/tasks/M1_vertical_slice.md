# M1: Vertical slice, "Salmon to Nigiri"

Goal: the whole loop with minimal content. The player starts doing everything by hand (through the Owner), automates the first steps, and the slice runs a full game day unattended at a profit. It has to look like the approved style frame.

Prerequisite: gate G1 approved (M0-09).

---

### M1-01 · Livestock core (sim)
Status: todo · Branch: — · Workstream: FARM · Depends on: M0-03, M0-05
Read: GDD §8.2 · CONTENT §2 (salmon), §1

Build:
- `LivestockSystem`, with:
  - **Containers:** the round tank first, with its water state (temperature, O2, nutrients, clarity, pathogens) and a feed hopper.
  - **Cohorts:** count, average weight, age, health, stress, accumulated quality.
- Until M2-01 adds pipes, water comes from a simple placeholder model: "connected to a source" or not. A tank with no flow drifts toward bad water.
- Growth, stress and health exactly as GDD §8.2 describes, with the bounded losses.
- Commands: `StockFry`, `FeedTank` (manual), `HarvestTank` (full, or partial by size), `WaterChange` (manual).
- Events: `fed`, `harvested`, `stress_warning`, `fish_lost`.
- Harvested fish become item stacks. Use a minimal item API, extended in M1-05.

Acceptance:
- [ ] Tests:
  - at ideal conditions, salmon reach market size in 3 days ±2%
  - out-of-range temperature slows growth as CONTENT §2 specifies
  - losses never exceed 5% per game hour, and only after the 2 h low-health window
  - partial harvest takes only fish at or above the threshold
- [ ] Determinism and save round-trip still pass with livestock present.

Notes for next agent: —

---

### M1-02 · Fish and tank visuals
Status: todo · Branch: — · Workstream: VIEW · Depends on: M0-09, M1-01 (stub the data if M1-01 isn't done)
Read: ART §7, §8 · TECH §5

Build:
- `TankView`: a MultiMesh school of min(count, 40) fish, sized by average weight, with boids inside the tank's bounds.
- The swim shader from M0-09.
- Stressed fish desaturate and move slowly.
- A feeding frenzy splash and bubbles on the `fed` event, and a splash and sparkle on `harvested`.
- Water tint follows clarity and nutrients: murky water turns greener.

Acceptance:
- [ ] A `-Sequence` screenshot of a tank shows the fish moving across frames.
- [ ] A tank with 20 fish and one with 2 fish look clearly different.
- [ ] 30 tanks on screen cost < 2 ms of render time, measured with `bench.ps1` and a stress scenario.

Notes for next agent: —

---

### M1-03 · Crops core (sim)
Status: todo · Branch: — · Workstream: FARM · Depends on: M0-03, M0-05
Read: GDD §8.3 · CONTENT §3 (rice, cucumber, shiso)

Build:
- `CropSystem`, with:
  - **Plots:** painted with the `PaintArea` command as a field or a paddy. Paddy walls are generated automatically.
  - **Per tile:** crop, stage, growth progress, moisture or water level, fertility.
- Until M2-03 adds irrigation, there are two placeholder watering modes: a manual "water" job, and "next to the well". A paddy needs to be flooded with a manual "flood" job.
- Commands: `PlantCrop`, `HarvestPlot`, `WaterPlot`, `FloodPaddy`. Harvested crops become items.
- Fertility drops on harvest.
- Mature crops become overripe after 1 game day and slowly lose quality.

Acceptance:
- [ ] Tests:
  - rice matures in 2 days when flooded, and not at all when dry
  - cucumber regrows 3 times
  - fertility drops 6 for rice and 10 for others
  - yield falls to 60% below 30 fertility

Notes for next agent: —

---

### M1-04 · Crop and terrain visuals
Status: todo · Branch: — · Workstream: VIEW · Depends on: M0-09, M1-03 (stub the data if needed)
Read: ART §3–5, §7–8

Build:
- `CropView`: a MultiMesh per crop per stage per chunk, with the sway shader.
- Paddy wall meshes, auto-tiled.
- `water_paddy` while a paddy is flooded.
- A ripening sparkle on mature crops, and a pop with an item arc on harvest.
- Painting plots: a drag-rectangle preview with the cost shown.

Acceptance:
- [ ] Screenshot: a 6 × 6 paddy with mixed stages and a 4 × 4 cucumber field, at noon and at golden hour.
- [ ] Every stage is readable at the default zoom. The agent checks this.

Notes for next agent: —

---

### M1-05 · Items, storage and freshness
Status: todo · Branch: — · Workstream: FARM · Depends on: M0-03
Read: GDD §8.5 · CONTENT §6

Build:
- Item stacks with type, quantity, grade and freshness.
- Freshness decays according to the storage type: ambient, cold or freezer. Spoiled items become compost (an item).
- Storage buildings: a shelf (ambient) and a cold storage unit (×0.25). Each has a capacity and per-item filters.
- An inventory query API for other systems (`count(item, min_grade, min_fresh)`, `take`, `put`).
- Placed loose items (crates on the ground) for the Owner and porters, until belts exist.

Acceptance:
- [ ] Tests:
  - salmon portions reach 0 freshness after 24 game hours at ambient and 96 h in cold storage
  - grade steps at 70 and 40
  - no raw dish below 40
  - spoiled stock becomes compost
  - `take` and `put` respect capacity and filters
  - no item is duplicated or lost across save and load

Notes for next agent: —

---

### M1-06 · Jobs, staff and the Owner (sim)
Status: todo · Branch: — · Workstream: SYS · Depends on: M0-05, M1-05
Read: GDD §6, §11 · TECH §4.4 · D9

Build:
- A `JobBoard` with job kinds for M1: feed, harvest tank, plant, harvest plot, water or flood, haul, operate station, cook, serve, clean.
- `StaffSystem`: staff agents with a role, skills, a wage and a position. Assignment as in TECH §4.4.
- `AStarGrid2D` walkability fed from the grid.
- **The Owner** is a staff entity with every role:
  - Clicked jobs get priority 100.
  - With no clicked jobs, the Owner auto-picks jobs like any staff member. This is how the game works before the player has hired anyone.
- `HireStaff` command, with a fixed candidate list for M1 (the board comes in M2-14).
- Basic shifts: staff work during their hours and walk to the staff entrance afterwards.

Acceptance:
- [ ] Tests:
  - the Owner does clicked jobs first
  - two staff never take the same job
  - unreachable jobs are skipped and flagged
  - a hired fish handler alone keeps a tank fed for 3 days
  - path requests stay under the per-tick cap

Notes for next agent: —

---

### M1-07 · Bean characters (view)
Status: todo · Branch: — · Workstream: VIEW + ART · Depends on: M0-09, M1-06 (stub the data if needed)
Read: ART §6, §8

Build:
- `CharacterView` with the procedural `bean_animator.gd`: walk, carry (crate over the head), work loops for chop, net, stir and plant, sit, eat, happy, impatient, bow, blink.
- Role accessories, and palette and hair variation driven by a seed per entity.
- Held-item display.
- Thought and speech bubbles (dish icon, clock, hearts, "!").
- Interpolated movement.

Acceptance:
- [ ] A screenshot sequence shows the Owner walking, carrying and working, readable at the default zoom.
- [ ] 300 beans in a `stress_customers` scenario (create it) hold 60 fps, or the agent writes up the bottleneck with a fix plan.

Notes for next agent: —

---

### M1-08 · Processing v1 (machine framework)
Status: todo · Branch: — · Workstream: FARM · Depends on: M1-05, M1-06
Read: GDD §8.4 · CONTENT §4 (fillet station, rice mill)

Build:
- `MachineSystem`:
  - placeable machines with input and output buffers
  - recipes from data, with progress
  - a needs-operator flag: an operator creates an "operate" job
  - a status enum: working, idle, no input, output full, no staff, broken (the broken state is unused until M2)
- Machines take input from adjacent loose crates or from porter hauls until belts exist. Keep this behind an interface so M2-04 ports can plug in.
- Two machines: the fillet station (salmon → 12 portions + 2 scraps, with a 30% roe chance) and the rice mill.
- `MachineView`: the working animation, status icons (ART §9 shapes) and output pops.

Acceptance:
- [ ] Tests: recipe timing, buffer limits, a full output stops production without losing items, and the operator requirement.
- [ ] Screenshot: both machines working, plus one showing an "output full" icon.

Notes for next agent: —

---

### M1-09 · Restaurant shell and cutaway
Status: todo · Branch: — · Workstream: RESTO + VIEW · Depends on: M0-05, M0-09
Read: GDD §9.1 · TECH §5 (cutaway)

Build:
- Enclosure model:
  - floor and wall painting on a town lot, with doors
  - room and zone inference: dining, kitchen, pantry
  - restaurant entity data: name, opening hours, menu reference
- Placeables: the counter with stools, the rice cooker, nigiri and maki stations, a pantry fridge (a cold storage subtype), and the *noren* door.
- The shack from CONTENT §13 placed by the map generator.
- Cutaway: roofs fade by zoom level and hover, and walls facing the camera lower when the camera rotates.
- `RenameRestaurant` and `SetOpeningHours` commands.

Acceptance:
- [ ] Screenshot: the shack interior is clearly visible in cutaway from all 4 camera rotations.
- [ ] Tests: zone inference on 3 layouts, and the opening-hours state at boundary times.

Notes for next agent: —

---

### M1-10 · Customers v1
Status: todo · Branch: — · Workstream: RESTO · Depends on: M1-06, M1-09
Read: GDD §9.7 · CONTENT §8 (office, local, family) · TECH §4.5

Build:
- The arrival generator. The reputation and style factors are fixed at 1 for now.
- Groups spawn at the train station stub and walk to the restaurant.
- The customer FSM: arrive, queue with patience, seat at the counter, order (picking from the menu by preference and budget), wait, eat, pay, review score, leave.
- Satisfaction from wait time, quality, freshness, price and variety.
- Review records are stored. The feed comes in M3-07.
- Events for the view: thought bubbles, a happy hop, an impatient puff.

Acceptance:
- [ ] Integration test: with 4 counter seats and an always-stocked pantry, about 6 groups arrive per hour at lunch and every group either eats or leaves after its patience runs out.
- [ ] No customer is stuck for more than 2 game hours. A watchdog test enforces this.
- [ ] Screenshot of a lunch rush with a queue at the door.

Notes for next agent: —

---

### M1-11 · Kitchen v1 and counter service
Status: todo · Branch: — · Workstream: RESTO · Depends on: M1-08, M1-10
Read: GDD §9.3 · CONTENT §5, §7 (salmon nigiri, kappa maki, tamago nigiri)

Build:
- The ticket queue. Stations pull tickets they have ingredients for.
- The rice cooker batches sushi rice into the warmer, with the 3 h hold limit and waste after it.
- The chef job: the Owner or a chef prepares the dish, then serves it to the counter seat.
- Dish quality = ingredient grade × freshness × chef skill × equipment tier.
- A sold-out state when there aren't enough ingredients.

Acceptance:
- [ ] Integration test: from a stocked pantry, 50 orders are served with correct ingredient deductions and quality math.
- [ ] Expired rice is wasted and counted.
- [ ] A sold-out dish is skipped by customers and lowers their satisfaction.

Notes for next agent: —

---

### M1-12 · Economy v1 and supplier
Status: todo · Branch: — · Workstream: SYS · Depends on: M1-05
Read: GDD §12 · CONTENT §11

Build:
- The coins ledger with categories.
- Wages (daily) and running costs (hourly).
- Building costs deducted on placement, with a refund of 50% on removal.
- The supplier: a `BuyFromSupplier` command, and delivery to the pantry or farm storage after a 30 game-minute lead time, carried by a supplier van bean.
- The co-op loan baseline: coins can go negative down to the credit limit, and purchases are blocked at the limit.
- A daily profit-and-loss record.

Acceptance:
- [ ] Tests: the ledger sums match, the credit limit blocks purchases but not wages, and supplier deliveries arrive on time.

Notes for next agent: —

---

### M1-13 · HUD v1, build menu and inspector
Status: todo · Branch: — · Workstream: UI · Depends on: M0-06, M1-12
Read: ART §9 · TECH §13 · GDD §15–16

Build:
- The UI theme resource and fonts (ART §9).
- The top bar: coins with a delta tick, day, time and weekday, and speed buttons.
- A minimal alerts tray (full system in M2-12).
- The build menu: categories Farm, Water, Restaurant and Decor, showing cost and footprint. Locked items are hidden.
- An inspector panel for tanks, plots, machines, storage, staff, customers and the restaurant, with actions (feed, harvest and so on as Owner jobs) and the menu toggle for the 3 dishes.
- A supplier panel.

Acceptance:
- [ ] Screenshot set: the HUD, the open build menu, and the inspector on a tank, a machine and the restaurant, at 100% and 150% UI scale.
- [ ] Every action in the slice can be done with the mouse alone.

Notes for next agent: —

---

### M1-14 · Day/night lighting and ambience v1
Status: todo · Branch: — · Workstream: VIEW + AUDIO · Depends on: M0-09, M1-09
Read: ART §4, §12

Build:
- The full day/night keyframe cycle driven by `GameClock`.
- Lanterns and windows turn emissive at dusk.
- Fireflies over the paddies at night.
- `AudioDirector` v1:
  - ambience layers (surf, restaurant murmur scaled by customer count, bubbles near tanks)
  - placeholder music loop (Q2)
  - the core sound effects for the slice
- Sound effects are capped per type.

Acceptance:
- [ ] Screenshots of the slice at 06:30, 12:00, 17:30, 20:00 and 23:00. The agent checks them against the keyframes in ART §4.
- [ ] Every sound file is listed in `assets/LICENSES.md`.

Notes for next agent: —

---

### M1-15 · First automation and an unattended day
Status: todo · Branch: — · Workstream: FARM + SYS + QA · Depends on: M1-01 to M1-12
Read: GDD §4 (R1–R2), §6

Build:
- The **auto-feeder** (CONTENT §4) on tanks.
- A **default rule stub**: "restock fry after harvest", plus the pantry's minimum-stock **auto-haul** (porter jobs from farm storage to the pantry). The full rules system arrives in M2-10, so keep this as plain building behavior.
- A **supplier auto-buy fallback** with a spending cap per day (GDD §14). It's on by default.
- The `slice` scenario: a competent player's setup at hour 1 (2 salmon tanks with auto-feeders, a rice paddy, the fillet station, the rice mill, a fish handler, a porter, a chef, and the shack serving 3 dishes).
- Balance metrics registered: coins, income by dish, customers served and lost, satisfaction, stock levels, idle staff percentage.

Acceptance:
- [ ] `tools/balance.ps1 -Scenario slice -Days 3` passes with no input: profit > 0 every day, no stall (the dish-served rate never drops to 0 during opening hours), no fish losses.
- [ ] The pacing check for the 10-minute and 30-minute rows in CONTENT §12, done by an agent playing through the start with the console, is reported in the card.

Notes for next agent: —

---

### M1-16 · Slice polish — **GATE G2**
Status: todo · Branch: — · Workstream: QA · Depends on: M1-15, M1-13, M1-14

Build:
- Fix everything the agent finds playing the slice for an hour of real time, with notes.
- A short `docs/PLAYTEST_M1.md` for the user: how to launch it, what to try, and what feedback is wanted (fun, look, pace, clarity).
- Rebuild the G1 style frame as a real `style_frame` scenario through sim commands, replacing the M0-09 hand-assembled showcase scene. The screenshot must match the approved frame.
- A screenshot gallery in `out/screens/m1/`.

Acceptance:
- [ ] **The user plays the slice and gives feedback.** Feedback is turned into new or updated cards before M2 starts.

Notes for next agent: —
