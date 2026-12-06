# M2: Automation core

Goal: the systems that make this a factory game: water networks, belts on both maps, machines with ports, drones and the export dock, the belt-fed kitchen line and serving robots, rules, menu planning, alerts and reports, and production stats. At the end, a mid-game setup runs 7 game days unattended with no stall.

Prerequisite: gate G2 feedback has been turned into cards.

---

### M2-01 · Water networks (sim)
Status: todo · Branch: — · Workstream: FARM · Depends on: M1-01
Read: GDD §8.1 · CONTENT §4 (water devices) · TECH §4.2 · D7

Build:
- Pipes and valves on the pipe layer, with union-find networks recomputed when the layout changes.
- Pumps: well and sea intake. The sea temperature is fixed for now; seasons come in M5.
- Inline devices: filter, aerator, heater/chiller, salt mixer, biofilter, UV sterilizer, settling pond.
- Consumers: tanks (replacing the M1 placeholder), plus hooks for paddies and fields that M2-03 uses.
- Drain ports and drain networks. A sea outfall lowers nearby sea quality.
- Supply and demand, satisfaction, mixing, and properties after the inline transforms.
- Valve commands. Valves stay rule-ready for M2-10.

Acceptance:
- [ ] Tests:
  - two separate networks never mix
  - a valve split works
  - mixing a 10 °C and a 20 °C source at equal flow gives 15 °C
  - with supply at half of demand, satisfaction is 0.5 for every consumer
  - an inline chiller cools its output network
  - a drain into a paddy raises its nutrients
  - a loop doesn't diverge
- [ ] Recomputing a network of 2,000 pipe tiles takes < 5 ms.

Notes for next agent: —

---

### M2-02 · Water visuals and overlay
Status: todo · Branch: — · Workstream: VIEW · Depends on: M2-01 (stub the data if needed), M0-09
Read: ART §7, §8 · GDD §15

Build:
- Auto-tiled pipe meshes (straight, corner, T, cross, valve), with drag-to-draw pipes and a cost preview.
- Device models and their working animations.
- The Water overlay (Tab): ground and props dim. Pipes are colored by type, with flow stripes scrolling at a speed proportional to flow, and a tooltip with the network's properties and satisfaction.

Acceptance:
- [ ] Screenshots: the normal view and the overlay of a network with salt, fresh and drain water.
- [ ] Flow direction and type are readable in the overlay without reading tooltips.

Notes for next agent: —

---

### M2-03 · Irrigation
Status: todo · Branch: — · Workstream: FARM · Depends on: M2-01, M1-03
Read: GDD §8.3 · CONTENT §3

Build:
- Sprinklers (radius 2) and drip lines (adjacent tiles) drawing from a network.
- Paddy inlet and outlet sluices: the water level follows inflow minus outflow.
- Stream beds (needing a minimum flow and temperature), ready for wasabi in M3.
- Nutrient water raises fertility (CONTENT §3).
- Remove the M1 manual-watering placeholder for automated plots. Manual watering stays for unconnected plots.

Acceptance:
- [ ] Tests: a sprinkler covers its radius, a paddy floods and holds at its level, drain water from a salmon tank raises paddy fertility by 2 per day, and a dry plot stalls growth with an alert.
- [ ] Screenshot: the salmon-to-paddy aquaponics loop in both the normal view and the overlay.

Notes for next agent: —

---

### M2-04 · Belts (sim)
Status: todo · Branch: — · Workstream: FARM · Depends on: M1-05, M1-08
Read: GDD §8.5 · TECH §4.3 · D8, D15

Build:
- Belt tiles, belt lines, and gap-based movement.
- Splitter (round-robin, or filtered), merger (with priority), filter gate, bridge.
- Storage in and out ramps.
- Machine **ports**: machines accept from belts that face into their input port and output onto belts leaving their output port. Replace the M1 adjacency interface.
- Tier 1 throughput is 2 crates per second (from data).

Acceptance:
- [ ] Tests:
  - throughput matches the data within 2%
  - a blocked output backs up without losing items
  - a filtered splitter routes correctly
  - a priority merger favors its priority input
  - save and load mid-flow keeps every item at the same offset
  - determinism holds
- [ ] `stress_belts` scenario: 3,000 items on belts at ≤ 1.5 ms per tick.

Notes for next agent: —

---

### M2-05 · Belt visuals and drag tool
Status: todo · Branch: — · Workstream: VIEW · Depends on: M2-04 (stub the data if needed)
Read: ART §5, §8

Build:
- Belt meshes with a scrolling texture whose speed follows the tier.
- Crates in a MultiMesh, with an icon on each crate, interpolated movement and a little bounce at transfers.
- A drag tool with automatic curves and a direction preview arrow.
- Placing splitters, mergers and filters, with the rotate key.

Acceptance:
- [ ] A screenshot sequence of a fillet station fed by a belt, with output belts splitting portions and scraps.
- [ ] No visual popping at line transfers when viewed frame by frame.

Notes for next agent: —

---

### M2-06 · Machines v2
Status: todo · Branch: — · Workstream: FARM · Depends on: M2-04
Read: GDD §8.4, §14 · CONTENT §4

Build:
- A recipe selector for multi-recipe machines.
- Tier upgrades: a station becomes a machine and no longer needs an operator.
- Breakdowns at a low chance per hour of running. Repairs are a mechanic job, or the Owner's.
- Utilization tracking: working, starved and blocked.
- The harvest pump and auto-feeder now connect to belts.
- The machines from CONTENT §4 that M2 needs: feed mill, composter, harvest pump, filleting machine.

Acceptance:
- [ ] The closed loop runs on its own in a test scenario: rice mill bran plus fillet scraps → feed mill → belt → auto-feeders.
- [ ] Breakdowns get repaired with no input, by a mechanic or by the Owner.

Notes for next agent: —

---

### M2-07 · Logistics: requests, provides and carrier drones
Status: todo · Branch: — · Workstream: FARM + SYS · Depends on: M2-04, M1-06, M1-17
Read: GDD §8.5 · CONTENT §5 (farm logistics pieces) · TECH §4.3 (drones), §4.4 · D18, D19

Build:
- Stock targets on storage and on the export dock (requests) and provide flags. The `LogisticsSystem` matches them, per map, and creates porter jobs or drone jobs.
- **Drone hubs** (farm map only): hubs, drones as movers (straight-line flight, one crate, reservations), service radius, a drone count per hub. Drones only carry; they never harvest.
- Export dock stock targets driven by the linked restaurant ("keep 40 rice, 30 salmon portions in the kitchen").
- Replace the M1-15 auto-haul stub with this system.

Acceptance:
- [ ] Tests: the export dock's request is fulfilled from farm cold storage by drones; two requests for one scarce item split fairly by priority; a drone never picks up outside its hub radius; a drone that can't drop waits and loses nothing; save and load mid-flight keeps every crate.
- [ ] Screenshot: drones carrying visible crates from cold storage to the export dock.

Notes for next agent: —

---

### M2-08 · Kitchen line on belts and serving robots (sim)
Status: todo · Branch: — · Workstream: RESTO · Depends on: M1-11, M2-04, M2-06
Read: GDD §9.3, §9.4 · CONTENT §5 · TECH §4.5 · D16

Build:
- Belts on interior maps (the M2-04 system, per map): import hatch output ports → stations and machines → the pass.
- Recipe switching on kitchen machines by line demand, with a manual override per machine.
- Automatic versions replacing stations (nigiri assembler, maki roller) using the M2-06 tier upgrade path. Mixer, oven and slicer from CONTENT §5 that M2 needs.
- **Serving robots** (H1): a dock by the pass, robots as movers that take the same serve jobs as servers, up to 3 plates per trip.
- The dishwasher (H1).
- Metrics: plates per hour, average ticket time, pass waiting time, waste %.

Acceptance:
- [ ] Integration test: a belt-fed line (hatch → rice cooker + portions → nigiri assembler → pass) with 2 serving robots serves the lunch rush with average ticket time under 10 game minutes and waste < 10%, with no staff in the kitchen.
- [ ] A blocked pass backs the line up to the hatch, then the dock, without losing items.

Notes for next agent: —

---

### M2-09 · Kitchen line, drone and dock visuals
Status: todo · Branch: — · Workstream: VIEW + ART · Depends on: M2-07, M2-08 (stub the data if needed)
Read: ART §4a, §6, §8, §11 (M2 row)

Build:
- Kitchen machine models and their working animations: rice cooker steam, the nigiri assembler's press, the maki roller, oven glow, mixer whirl.
- Plates popping onto the pass. Servers and serving robots carrying plates. Plate clatter.
- Drones: bobbing flight, a little shadow, a crate hanging underneath, landing and takeoff at hubs.
- Export dock chute and import hatch arrival animations.

Acceptance:
- [ ] A screenshot sequence of the kitchen line at a rush, from hatch to table. It's the hero shot of the restaurant and should be the most satisfying thing on screen. The agent self-reviews it against ART §1 and §4a.
- [ ] A screenshot sequence of drones feeding the export dock.

Notes for next agent: —

---

### M2-10 · Rules system v1
Status: todo · Branch: — · Workstream: SYS · Depends on: M2-01, M2-07, M2-08
Read: GDD §10 · TECH §4.6 · `data/rules_templates.json`

Build:
- The rule-card data model, the evaluator (every 10 ticks), cooldowns, and actions emitted as commands.
- Every condition and action from GDD §10 whose systems exist at this point.
- Default rule templates per building type, applied when the building is placed: tank harvest at market size and restock, export dock stock targets, kitchen recipe switching, supplier auto-buy with a cap.
- The rules editor UI: a card list on the inspector, condition and action pickers, a template picker, and the debugger line ("last fired / why not").
- The rule glyph pulse in the view.

Acceptance:
- [ ] Tests: each condition type evaluates correctly, cooldowns are respected, an AND/OR combination works, and a rule with an invalid target disables itself with an alert.
- [ ] A new player who never opens the editor still has a working farm, thanks to the defaults.

Notes for next agent: —

---

### M2-11 · Menu planner v1
Status: todo · Branch: — · Workstream: RESTO + UI · Depends on: M2-08, M1-12
Read: GDD §9.5

Build:
- The planner panel per restaurant and service mode. For each dish: enabled, price or plate tier, ingredient cost (homegrown vs. supplier), margin, prep time, days of stock, demand by segment, tags.
- Variety and complexity effects (GDD §9.5).
- The specials board: up to 3, set by hand or by rule.
- Warnings: a dish with no ingredient source, or a margin below 0.

Acceptance:
- [ ] Changing a price changes demand in the next game hour, shown by a test and visible in the stats.
- [ ] Screenshot of the planner with 3 dishes, one of them showing a warning.

Notes for next agent: —

---

### M2-12 · Alerts and reports
Status: todo · Branch: — · Workstream: SYS + UI · Depends on: M1-13
Read: GDD §4 (R3–R4), §14, §15

Build:
- `AlertSystem`: severities, keys for grouping duplicates, auto-resolve conditions, and "Go to" and "Suggested fix" for every alert type from GDD §14.
- The alerts tray UI.
- **The shift report**, at the end of each game day: income and costs, dishes served, best dish, customers lost, reviews, alerts raised and resolved, suggestions.
- **The "Since you looked" report**: shown when focus returns after ≥ 10 real minutes (the threshold is a setting), with the same structure covering that real-time window. Uses FocusManager.

Acceptance:
- [ ] Tests: a duplicate alert raised 10 times shows once with a count, and an alert resolves when its condition clears.
- [ ] The reports' numbers match the ledger and stats exactly (test).
- [ ] Screenshots of both reports.

Notes for next agent: —

---

### M2-13 · Production statistics
Status: todo · Branch: — · Workstream: SYS + UI · Depends on: M2-04, M2-06
Read: GDD §15 · TECH §4.7

Build:
- `StatsSystem` produced and consumed counters per item, in ring buffers covering 1 hour, 1 day and 7 days.
- Machine utilization.
- The stats panel: per-item rate graphs (follow a `dataviz` skill for the chart styling if the agent has one), the top bottlenecks, and coins per hour.
- Bottleneck hints, for example "Rice cooker idle 40%: waiting on vinegar".

Acceptance:
- [ ] Rates match the actual counts in a controlled test scenario within 1%.
- [ ] Screenshot of the stats panel, with graphs readable at 100% UI scale.

Notes for next agent: —

---

### M2-14 · Staff v2
Status: todo · Branch: — · Workstream: SYS + UI · Depends on: M1-06
Read: GDD §11

Build:
- A candidate board (3 candidates, refreshed daily).
- Skills that grow with practice. Wages that scale with skill.
- Shift auto-generation from opening hours and farm needs, plus an editable schedule.
- A break room, morale (speed ±15%), and the quitting rule with its warning.
- The staff panel.

Acceptance:
- [ ] Tests: skill growth curve, morale effects, auto-shifts covering opening hours.
- [ ] Screenshot of the staff panel and the schedule.

Notes for next agent: —

---

### M2-15 · Seven unattended days and the deadlock detector
Status: todo · Branch: — · Workstream: QA · Depends on: M2-01 to M2-14
Read: GDD §4, §14 · CONTENT §12

Build:
- The `mid_game` scenario, roughly the 3-hour row of the pacing table: water treatment, belts, the feed loop, a drone hub feeding the export dock, a belt-fed kitchen line with serving robots, and 8 dishes.
- A deadlock and stall detector (debug and balance): it flags any production chain with zero throughput for more than 2 game hours while it has inputs or demand, and names the blocking entity.
- Balance tuning for M2 content so the run passes.

- Orchestrator note (M0-11): build the `ScenarioRecorder` behind the console's `scenario save <name>` stub. It needs an optional per-command `at_minute` field in the scenario format (TECH §10).
Acceptance:
- [ ] `tools/balance.ps1 -Scenario mid_game -Days 7` with no input: profit > 0 every day, no stall reported, fish losses < 1%, kitchen waste < 10%.
- [ ] `tools/bench.ps1 -Scenario mid_game`: tick ≤ 3 ms on average.

Notes for next agent: —

---

### M2-16 · Automation feel check — **GATE G3**
Status: todo · Branch: — · Workstream: QA

Build:
- `docs/PLAYTEST_M2.md`: a guided session that starts from the slice and builds up to `mid_game`. Focus questions: does automating feel satisfying, is the kitchen line fun to watch, do the two maps feel connected, and are the rules understandable?

Acceptance:
- [ ] **The user plays and gives feedback.** It's turned into cards, and the M3–M6 cards are refined.

Notes for next agent: —
