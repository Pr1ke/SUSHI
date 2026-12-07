# M3: Content and progression

Goal: enough content and progression for 10+ hours of play. Most of these tasks are data plus models plus small system extensions, so they parallelize well. Every content task adds its definitions to `data/`, its models through the Blender pipeline, its icons through the icon baker, and a scenario that shows it off.

Prerequisite: gate G3 feedback has been turned into cards.

---

### M3-01 · Species expansion
Status: todo · Branch: — · Workstream: FARM + ART · Depends on: M2-01
Read: GDD §8.2 · CONTENT §2 · ART §7

Build:
- Every species in CONTENT §2 **except tuna** (which comes in M5-03), with distinct models, boids tuning and swim parameters.
- New containers: raceway, dug pond, sea pen (on sea tiles, using sea water directly, scallop nets).
- Quirks:
  - an octopus tank-lid upgrade, with octopus escaping without it (a wandering octopus that staff catch: a cute event)
  - scallops clean nearby water
  - urchins eat kelp
  - eels can't be bred (this matters later)
- Ornamental fish: koi, goldfish, glowfin (emissive at night).

Acceptance:
- [ ] For every species: a growth test at ideal conditions, a test of its water need, and a screenshot of a tank.
- [ ] Every species is recognizable in a lineup screenshot at the default zoom.

Notes for next agent: —

---

### M3-02 · Crops expansion and sea lines
Status: todo · Branch: — · Workstream: FARM + ART · Depends on: M2-03
Read: GDD §8.3 · CONTENT §3

Build:
- Every crop in CONTENT §3.
- Orchard trees (2 × 2, maturity then repeating fruit).
- Sea lines (nori, kelp and wakame on sea tiles).
- Wasabi stream beds (using M2-03).
- Tea rows on hill tiles.
- Stage models for each crop.

Acceptance:
- [ ] Growth and yield tests per crop.
- [ ] Screenshot of the hills zone: wasabi terraces with flowing water, and tea rows.

Notes for next agent: —

---

### M3-03 · Processing chains
Status: todo · Branch: — · Workstream: FARM + ART · Depends on: M2-06
Read: CONTENT §4 · GDD §8.4

Build:
- The salt pan (sunlight only), vinegar cellar, soy brewery, miso vat, nori press, pickling station, roe curer and tare kettle.
- Long-timer machines show their progress on the model: fill levels and bubbling.

Acceptance:
- [ ] Recipe tests for each machine.
- [ ] A `chains` scenario producing vinegar, soy sauce and nori from raw inputs entirely on belts. Screenshot included.

Notes for next agent: —

---

### M3-04 · Dishes and stations expansion
Status: todo · Branch: — · Workstream: RESTO + ART · Depends on: M2-08, M3-03
Read: CONTENT §5, §7 · GDD §9.3

Build:
- Every dish in CONTENT §7 except the tuna dishes (M5-03), plus dish models for plates and the belt.
- Stations and machines: torch and grill, fryer, soup pot, tea urn, wasabi grater, mixer, oven, slicer, nigiri assembler, maki roller, auto slicer.
- Multi-step dishes (fryer → maki).
- Omakase at the counter (counter only, chef skill 4+).

Acceptance:
- [ ] A test for every dish: ingredients deducted, the correct station, quality math.
- [ ] A dish lineup screenshot. Each dish is identifiable on a moving belt.

Notes for next agent: —

---

### M3-05 · Research and unlocks
Status: todo · Branch: — · Workstream: SYS + UI · Depends on: M1-12
Read: GDD §13 · CONTENT §10

Build:
- Know-how earning (CONTENT §10).
- The research tree data with all 5 branches, star gates, and unlock effects (build-menu visibility, dishes, species, machines).
- The research panel: a node graph with costs, previews of what each node unlocks, and the current goal.

- Orchestrator note (M1-05): cold storage is `start` in data because research didn't exist yet. Move it to L2 as CONTENT §10 says.
Acceptance:
- [ ] Tests: unlocking a node reveals exactly its listed content, and star-gated nodes refuse to unlock below the required rating.
- [ ] Screenshot of the research panel.

Notes for next agent: —

---

### M3-06 · Market
Status: todo · Branch: — · Workstream: SYS + UI · Depends on: M1-12, M2-10
Read: GDD §12

Build:
- A market stall in town. Per-item sell prices follow supply and demand, a daily noise curve, and events. Selling volume pushes the price down.
- Buy and sell commands. Rule actions for auto-sell and auto-buy with price limits.
- The market panel with price-history graphs.

Acceptance:
- [ ] Tests: selling 100 units in one hour lowers the price as the model says, and the price recovers over time.
- [ ] A rule-driven auto-sell of surplus scallops works over 3 days.

Notes for next agent: —

---

### M3-07 · Reputation, reviews and critics
Status: todo · Branch: — · Workstream: RESTO · Depends on: M1-10
Read: GDD §9.8 · CONTENT §8

Build:
- The rolling star rating.
- Templated review text: 50 or more templates across the segments, with slots for dish names, style and complaints. Reviews have personality, can be funny, and are never mean-spirited.
- The review feed panel.
- Critic visits at the thresholds, with ×10 review weight.
- Star milestone celebrations.

Acceptance:
- [ ] Tests: star math, the critic trigger, and review weighting.
- [ ] 20 sample reviews pasted into the card notes for tone review.

Notes for next agent: —

---

### M3-08 · Restaurant styles, decor and aquariums
Status: todo · Branch: — · Workstream: RESTO + ART · Depends on: M1-09
Read: GDD §9.6 · CONTENT §9 · ART §11

Build:
- 5 decor kits with 12–20 items each, with style tags and beauty points.
- Wall and floor material variants per style.
- Style score and ambience.
- Segment attraction and price-tolerance effects.
- Signage and *noren* color customization.
- Display aquariums using the ornamental fish. *Ikesu* live tanks, stocked from the farm by delivery.
- The interior music per style (placeholders allowed, Q2).

Acceptance:
- [ ] 5 screenshots: the same restaurant layout decorated in each style, each clearly distinct.
- [ ] Tests: style score math, and the segment mix shifting with style in a balance run.

Notes for next agent: —

---

### M3-09 · Customer segments (full)
Status: todo · Branch: — · Workstream: RESTO · Depends on: M3-07, M3-08
Read: CONTENT §8 · TECH §4.5

Build:
- All 7 segments with their schedules, budgets, preferences, seat preferences and style affinities.
- Weekday and weekend curves.
- Tourist buses from 3★.
- Customer visual variants per segment (families with small beans, tourists with cameras and hats).

Acceptance:
- [ ] A balance run shows the expected arrival curves per segment, with the CSV plotted in the card.

Notes for next agent: —

---

### M3-10 · Land expansion and zones
Status: todo · Branch: — · Workstream: CORE + ART · Depends on: M0-05
Read: GDD §7

Build:
- Buying land plots, with the UI: plot outlines and prices on the map.
- Clearing rocks and trees.
- Finished terrain art for every zone (coast, lowlands, hills with a stream, farmyard, town), including props: town buildings that aren't ours, the station, the market street and harbor boats as ambient life.

Acceptance:
- [ ] Screenshot tour of the full island, one per zone, plus an overview zoomed all the way out.

Notes for next agent: —

---

### M3-11 · Service modes and the kaiten loop
Status: todo · Branch: — · Workstream: RESTO + VIEW · Depends on: M2-08, M2-14
Read: GDD §9.2, §9.4 · CONTENT §5, §7 (plate tiers) · TECH §4.5

Build:
- **Table conveyors** (H3): belts from the pass that end at a table group, plates pre-assigned to that table's tickets.
- The takeout window with bentos.
- **The kaiten loop** (H4): a closed loop the player draws, seats along the outside, plates fed from a belt port by the quota policy (min and max per dish, weighted by observed demand), customer pick logic, plate tiers and checkout by plate count, freshness removal at T into the waste bin. Visuals: moving colored plates, the customer grab, growing plate stacks.

Acceptance:
- [ ] Integration tests for each mode.
- [ ] A kaiten test: a 20-tile loop with 10 seats fed by a belt line serves the lunch rush with waste < 15%. Plate prices snap to tiers; stale plates are removed at T ± 1 tick.
- [ ] A mixed restaurant (counter + tables + kaiten) serves a weekend rush without deadlock.

Notes for next agent: —

---

### M3-12 · Logistics tier 2 and drone upgrades
Status: todo · Branch: — · Workstream: FARM + VIEW · Depends on: M2-07
Read: GDD §8.5 · CONTENT §5, §10 (L4–L5)

Build:
- Tier-2 belts (4 per second), on both kinds of map.
- The freezer.
- Dock and hatch throughput ×2 (L4) and a second hatch output port.
- The drone upgrade (speed, radius) and extra drones per hub (L5).
- One export dock feeding several restaurants with a split rule (L5).

- Orchestrator note (M1-05): the freezer rule "raw dishes made from frozen items drop one grade, except tuna" needs a `frozen` flag on `ItemStack`. Not built yet.
Acceptance:
- [ ] Tests: upgraded throughput matches data; a split dock shares fairly between two restaurants by their requests.
- [ ] A screenshot sequence of a busy drone network at dusk.

Notes for next agent: —

---

### M3-13 · Blueprints, copy and paste
Status: todo · Branch: — · Workstream: CORE + UI · Depends on: M2-04, M2-10

Build:
- Area select, then copy and paste. This includes rotating the paste, and the structures, rules, recipes and filters inside the area.
- A blueprint library: save, name and paste, stored in `user://blueprints/`.
- The paste ghost with a total cost.

Acceptance:
- [ ] Copying a working salmon tank → fillet → storage cell and pasting it elsewhere works immediately (test with a scenario).

Notes for next agent: —

---

### M3-14 · Notebook goals
Status: todo · Branch: — · Workstream: SYS + UI · Depends on: M3-05
Read: GDD §13 · Q5

Build:
- A goal system with 3 active goals at a time, about 60 goals in total in data, covering the first 20 hours.
- Rewards (coins, Know-how, decor).
- The notebook UI, styled like Grandma's handwritten notebook. No story dialogue until Q5 is answered.

Acceptance:
- [ ] Goals chain from the start to 4★ without dead ends (a data test).

Notes for next agent: —

---

### M3-15 · Balance pass 1
Status: todo · Branch: — · Workstream: QA · Depends on: all M3 tasks
Read: CONTENT §12

Build:
- The `late_game` scenario.
- Balance tuning across every data file to hit the pacing table rows up to 8 hours and the idle ratio (R6).
- `out/balance/pass1.md`: findings, every number changed and why. Update CONTENT.md to match.

Acceptance:
- [ ] The pacing rows up to 8 h pass in harness simulations (a scripted "competent player" command log).
- [ ] The idle income ratio is between 50 and 70%.
- [ ] 7 unattended days in `late_game` with no stall.

Notes for next agent: —
