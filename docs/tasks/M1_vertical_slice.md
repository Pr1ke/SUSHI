# M1: Vertical slice, "Salmon to Nigiri"

Goal: the whole loop with minimal content. The player starts doing everything by hand (through the Owner), automates the first steps, and the slice runs a full game day unattended at a profit. It has to look like the approved style frame.

Prerequisite: gate G1 approved (M0-09).

---

### M1-01 · Livestock core (sim)
Status: review · Branch: task/M1-01-livestock-core · Workstream: FARM · Depends on: M0-03, M0-05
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
- [x] Tests:
  - at ideal conditions, salmon reach market size in 3 days ±2%
  - out-of-range temperature slows growth as CONTENT §2 specifies
  - losses never exceed 5% per game hour, and only after the 2 h low-health window
  - partial harvest takes only fish at or above the threshold
- [x] Determinism and save round-trip still pass with livestock present.

Evidence (2026-12-07, after merging main with M1-03):
- `tools/test.ps1`: 55 scripts, 457 tests, 4,014 asserts, all pass. M1-01 adds 5 scripts and 43 tests: `tests/sim/test_livestock_{growth,health,commands}.gd`, `tests/integration/test_livestock_save.gd`, `tests/data/test_livestock_content.gd`, plus `tests/support/livestock_test_support.gd`. `tools/lint.ps1`: `checked 233, failed 0`, PASS.
- **3 days ±2%** (`test_salmon_reach_market_size_in_3_days_at_ideal_conditions`): a full tank of 20 on a sea intake, hopper kept full. At 2.94 days the median fish is short of market size and the average weight is under 98% of 4 kg; at 3.06 days progress is ≥ 1 and the average weight is within 2% of 4 kg. The condition never left 1.0 over the whole run (oxygen stays ≥ 7 mg/L with 80 kg of salmon in the tank), no losses, health 1, stress 0. Progress is exactly t ÷ 3 days at ideal conditions.
- **Temperature (CONTENT §2):** a day pinned 2.5 °C above the range grows 70% of a normal day, 5 °C below grows 40%, 5.5 °C above grows nothing; the factor function is checked at 1, 2.5, 5, 5.1 and 6 °C out on both sides.
- **Bounded losses** (`test_livestock_health.gd`): health pinned at 0: the first death comes after more than 120 min, at most 1 fish (5% of 20) in any 60-minute window over 20 h, and the 5%/h cap is actually reached (≥ 10 lost). A dip to 15% health that recovers within 2 h loses nothing. Real bad water (oxygen pinned at 0): exactly one `stress_warning` (cause `oxygen`), long before any loss; health under 20% later, the first loss more than 2 h after that, never more than 1 per hour.
- **Partial harvest** (`test_livestock_commands.gd`): at progress 0.98, a 4 kg threshold takes exactly the 6 fish at 4 kg, every fish left is under 4 kg, and the output holds 6 whole salmon. A 3.9 kg threshold takes the fish ≥ 3.9 kg and counts them by weight. A threshold nobody reaches is rejected.
- **Determinism and saves** (`test_livestock_save.gd`, on the `livestock` scenario with a water change, a feed top-up and a partial harvest during the run): two runs of 36,000 ticks give the same hash (another seed differs); a JSON save at tick 36,001 (with harvested items in the output and a stressed tank) loads with an equal hash and both worlds stay equal to tick 48,000; four reloads at ticks 777, 12,345, 23,456 and 31,111 keep the hash and the future. The existing `test_determinism`, `test_save*` and `test_scenarios` (now also over `livestock`) pass.
- **Fast-forward** (TECH §7): one game day coarse vs live: growth is 85% of live (never more), feed, nutrients and stress match live within tolerance. 24 game days of catch-up for two tanks run in well under 2 s with every value in range.
- **Balance:** `tools/balance.ps1 -Scenario livestock -Days 3` PASS, 72 rows in 1.9 s. Connected tank (10 fish): grows on schedule, 5 of its fish at 4 kg at hour 72 exactly (the faster half). Unconnected tank (10 fish): first losses around hour 26, 9 lost by hour 72, gradual (`fish_lost` 0 → 2 → 4 → 6 ...).

Notes for next agent:
- **What exists** (`src/sim/livestock/`): `LivestockSystem` (id `livestock`, slot LIVESTOCK), `LivestockModel` (the stateless rules), `TankState`, `TankWater`, `Cohort`, `WaterLink` (the placeholder water rule), `TankCommand` (abstract) and `StockFryCommand`, `FeedTankCommand`, `HarvestTankCommand`, `WaterChangeCommand`. `src/core/content/defs/livestock_tuning.gd` (`balance().livestock`). `src/debug/metrics/livestock_metrics.gd`. `scenarios/livestock.json`.
- **Queries** (`LivestockSystem.of(world)`): `tank(id)`, `tank_ids()`, `tanks_on(map)`, `total_fish()`, `total_biomass_kg(world)`, `total_market_ready(world)`, `capacity(world, tank, species)`, `feed_space(world, tank)`, `grade_of(world, id)` (0..3, -1 empty), `condition_report(world, id)` → `{factors: {temperature, oxygen, nutrients, clarity, salinity}, limiting, condition, fed, grade, connected}`, `peek_tank(world, map, id)` (no side effects). Tanks are keyed by the placed structure's entity id; every placed building of kind `container` gets one, on every map.
- **Tank state shape:** `TankState { id, map_id, def_id, water: TankWater, feed (hopper units), cohort: Cohort or null, output: Array[ItemStack] }` plus derived, unsaved `connected`, `source_ids`, `source`. `TankWater { temp_c, oxygen (mg/L), nutrients 0..100, clarity 0..1, pathogens 0..1, salinity salt|fresh|brackish }`. `Cohort { species, count, progress, g_lo, g_hi, age_min, health, stress, quality_sum, quality_min, low_health_min, loss_accum, hunger_min, sick, stress_warned }` with `mean_size_fraction()` (0 fry .. 1 market), `size_fractions()`, `avg_weight_kg(def)`, `biomass_kg(def)`, `weight_of(def, i)`, `count_at_or_above(def, kg)`, `avg_condition()`.
- **Actions** (commands call these; jobs and machines can too): `ensure_tank`, `add_feed(world, id, units) -> accepted`, `stock(world, id, species, n)`, `harvest(world, id, min_kg) -> ItemStack` (≤ 0 = full), `water_change(world, id)`, `take_output(id, item, max_qty = -1) -> Array[ItemStack]`.
- **Commands** (map first, D4): `StockFryCommand.new(map, tank, species, count)` (empty tank only, ≤ capacity, pays `fry_cost` each), `FeedTankCommand.new(map, tank, amount = 0)` (0 fills the hopper; stocked tank only), `HarvestTankCommand.new(map, tank, min_kg = 0)`, `WaterChangeCommand.new(map, tank)`. `tank` is the structure id; with 0, set `.at` to any footprint tile (log form `{"map", "x", "y"}` instead of `{"map", "tank"}`), which scenarios use because ids depend on placement order.
- **Events** (entity = tank id; data always has `map`): `fed` {item, amount, hopper}, `harvested` {species, fish, item, qty, grade, avg_kg, partial}, `stress_warning` {species, stress, cause = a need name or `hunger`}, `fish_lost` {species, count, remaining, reason = `health` or `removed`}, plus `stocked` {species, count}, `water_changed` {fraction} and `fish_sick` {species, pathogens}. Constants on `LivestockSystem.EVENT_*`. Note M1-03's crops also push a `harvested` type: check that the entity is a tank (`LivestockSystem.of(world).tank(e.entity)`).
- **For M1-02 (fish visuals):** school size `tank.fish_count()`, fish size `cohort.mean_size_fraction()` (or `size_fractions()` per fish), stress `cohort.stress` (0..1), water tint from `water.clarity` and `water.nutrients`. Splashes on `fed` and `harvested`. The `livestock` scenario has a healthy tank (42,116) and a stressed one (42,120); camera presets `default` and `overview`.
- **For M1-05 (items):** harvests produce `ItemStack.of(species.harvest_item, qty, grade)` at freshness 100 into `tank.output` (merged by item and grade; no capacity limit yet). Move them out with `take_output`. Whole fish (`salmon`) are seafood; decay in the buffer is M1-05's call (today nothing decays there).
- **For M1-06 (jobs):** feed job = `add_feed` (the hopper takes `feed_space`), harvest job = `harvest` then haul from `take_output`, water change job = `water_change`. `FeedTankCommand` buys the pellets on the spot at the supplier price as a placeholder; once storage exists, a feed job should take pellets from storage instead. `condition_report(...).fed` and `tank.feed` tell when a tank needs feeding (20 salmon eat 20 units a day; the hopper holds 40).
- **For M1-15 (auto-feeder, restock rule):** call `add_feed` on a schedule and `stock` after a harvest leaves the tank empty (`tank.is_stocked()`).
- **For M2-01 (water):** replace `WaterLink.refresh` (sets `connected`, `source_ids`, `source`); `LivestockModel.update_water` already moves the water toward `tank.source` at draw ÷ volume per minute, which is TECH §4.2's container rule. Drop the `livestock` water-placeholder numbers from `balance.json` once networks own them.
- **Decisions** (small gaps, decided here):
  - **Water placeholder rule:** a tank is connected when a `water_source` building touches its footprint edge, or a 4-neighbour run of pipe tiles starting next to the tank reaches a tile next to a source. Pipes don't pass through other buildings; supply capacity is ignored. Sources mix by `supply_lpm`; the sea intake delivers `sea_temp_c`, fresh + salt make brackish. Unconnected water warms toward `ambient_temp_c`, loses oxygen to the fish, and gathers waste, murk and pathogens. The new-game tank is **not** connected (its pipe stops at the unbuilt sea intake site, CONTENT §13), so a player who stocks it before building the intake will see stress within hours: the `stress_warning` names the cause, and `WaterChange` (free, 50%) buys time.
  - **Size spread:** fish in a cohort grow at 1 ± 5% of the median rate, evenly spread, so partial harvest by size works without tracking individuals. Losses take the smallest fish, a partial harvest the largest. Fish stop growing at market size.
  - **No harvest exploit:** harvested fish give `floor(harvested kg ÷ market kg)` whole fish, at most one each, so harvesting fry is worthless.
  - **One cohort per tank:** `StockFry` needs an empty tank. Removing a stocked tank loses its fish (`fish_lost`, reason `removed`); UI should confirm first.
  - **Condition = the lowest need factor** (so the UI can name what limits growth); growth also needs feed. Hunger stops growth at once and counts as stress after 24 h (GDD §14). Grades: see OPEN_QUESTIONS Q8 (placeholder: ideal = B).
  - **Sickness:** below 50% health with pathogens above 0.3, a 10%/h chance (`world.rng(&"livestock")`); it costs extra health and ends when pathogens fall back.
  - **Fast-forward** runs the live rules in 5-minute sub-steps with growth × `ff_efficiency` (0.85, CONTENT §1), so catch-up never grows more than live play.
  - Every new number is in `balance.json` / `species.json` and the new CONTENT §2 "Weights" and "Livestock model" tables.
- **Gotchas.**
  - Godot 4.7's JSON parser can read a float back one bit off; all livestock floats are saved with `ExactFloat.encode` (M1-03's helper). Do the same for any accumulating float.
  - `validate()` must not change the world (views dry-run it): use `TankCommand.tank_view` (peek) there and `tank_state` (registers) in `apply`.
  - Commands can run on tick 0 before the system's first grid scan; `ensure_tank`/`peek_tank` handle that.
  - `tests/data/test_content_db.gd`'s inline broken species now carries the two weight fields (required fields).


---

### M1-02 · Fish and tank visuals
Status: review · Branch: task/M1-02-fish-visuals · Workstream: VIEW · Depends on: M0-09, M1-01 (stub the data if M1-01 isn't done)
Read: ART §7, §8 · TECH §5

Build:
- `TankView`: a MultiMesh school of min(count, 40) fish, sized by average weight, with boids inside the tank's bounds.
- The swim shader from M0-09.
- Stressed fish desaturate and move slowly.
- A feeding frenzy splash and bubbles on the `fed` event, and a splash and sparkle on `harvested`.
- Water tint follows clarity and nutrients: murky water turns greener.

Acceptance:
- [x] A `-Sequence` screenshot of a tank shows the fish moving across frames.
- [x] A tank with 20 fish and one with 2 fish look clearly different.
- [x] 30 tanks on screen cost < 2 ms of render time, measured with `bench.ps1` and a stress scenario.

Evidence (2026-12-07, after merging main with M1-05):
- `tools/test.ps1`: 64 scripts, 525 tests, 8,047 asserts, all pass. M1-02 adds `tests/view/test_tanks_view.gd` (18 tests: one view per tank on its footprint, school = cohort count capped at 40, 20 vs 2 fish, cube-root size curve, murk mapping, still water turns murky and stressed, stressed fish swim slower, `fed` frenzy with pellets and bubbles that rise and end, `harvested` splash and sparkles, other entities' events ignored, rebuild on placement, round-robin re-read without events, the fish budget, off-screen tanks skip boids, a school resize keeps its fish, sprites expire, atlas masks, buffer math equal to `Basis.looking_at`) and updates `test_structure_placeholders.gd` (tanks get no box any more). `tools/lint.ps1`: 263 checked, 0 failed.
- **Motion** (`tools/screenshot.ps1 -Scenario tanks -Camera tank_full -Time 17:30 -Sequence`): `out/screens/m1-02/final/tanks_tank_full_1730_f0..f4.png`, contact sheet `sequence_sheet.png`. Every salmon is somewhere else in each frame.
- **20 vs 2** (`-Camera tank_full` and `-Camera tank_few`): `out/screens/m1-02/final/twenty_vs_two.png`. A full school of orange salmon behind the glass next to a nearly empty tank. `tanks_pair_1730.png` shows both plus the murky tank in one frame.
- **Effects:** `out/screens/m1-02/fed/fed_sheet.png` (`--tank-fx=fed --tank-fx-at=1.9`: pellets, 1 px foam droplets, the school crowding the surface) and `out/screens/m1-02/harvest/harvest_sheet.png` (`--tank-fx=harvested`: splash and gold pixel sparkles that twinkle and dither out). Murk: `out/screens/m1-02/v4/tanks_tank_murky_1730.png` (the unconnected tank turns dithered algae green and hides its fish).
- **30 tanks** (`scenarios/stress_tanks.json`, 30 tanks of 20 salmon plus the empty starting tank, all on screen at zoom 22; `out/screens/m1-02/stress/stress_tanks_default.png`). 1920 × 1080, RTX 3080, Ryzen 5 3600; reports in `out/bench/`:

  | Run | fps | Frame ms avg (p99) | Render GPU ms | Render CPU ms |
  |---|---:|---:|---:|---:|
  | `bench.ps1 -Scenario stress_tanks` (vsync, 180 Hz monitor) | 180.0 | 5.56 (5.56) | 1.12 | 0.31 |
  | `-NoVsync` | 470.6 | 2.13 (2.78) | 0.56 | 0.29 |
  | `-NoVsync --no-tanks` (baseline, same scenario and camera) | 1,616 | 0.62 (1.04) | 0.39 | 0.20 |

  The 30 tanks cost **0.26 ms of render time** (GPU +0.17, render CPU +0.09 against the baseline) and **1.5 ms of frame time in total**, including the GDScript boids, smoothing and effects. Both are under 2 ms. The vsync run's higher GPU time is the card idling at a lower clock.
- **Against G1** (`docs/art/g1/g1b_farm_px3.png`): close-ups match the frame's tank: the same model, glass rim highlights, floor caustics, and orange salmon visible through the glass in the mid band. Everything stays on palette with 1 px outlines and no soft particles. Differences: our fish are drawn by weight, so a young school is visibly smaller than G1's market-size salmon; at the default zoom 22 the fish are small specks (G1's frame is closer, about size 11); water is slightly clearer than G1 (fog 0.7 instead of 1.1, see decisions).

Notes for next agent:
- **Files** (`src/view/fish/`): `TanksView` (one per map, the node `WorldView/Tanks`), `TankView` (one tank), `TankFx` (pixel sprites for all tanks of a map), `FishSchool` (changed). Plus `assets/shaders/pixel_particle.gdshader`, `water_tank.gdshader` (`murk` is now an `instance uniform`), `scenarios/tanks.json` and `scenarios/stress_tanks.json`, close-up presets in `scenarios/livestock.json` (`tank_a`, `tank_b`, `tanks`).
- **TankView API.**
  - `TankView.create(id, def_id, quarter_turns, fx, seed)`; `has_model(def_id)` (only `round_tank` → `tank_round` today, `TANK_MODELS`).
  - `show_state(tank_state, content)` sets targets: school size `school_size(count)` = min(count, 40), fish scale `fish_scale_for(avg_kg, market_kg)` (0.9 × cube root of the weight ratio, at least 0.34), stress, `murk_for(clarity, nutrients, sea_clarity)`, `connected`.
  - `update_view(dt, on_screen)` smooths toward the targets and runs the frenzy and inlet-bubble timers; `step_school()` moves the boids by the time they waited; `snap_to_targets()` for fresh views.
  - `on_event(type, data)` for `fed` (pellets from the hopper, bubbles, a 4 s frenzy where the school rises to the feed point with splashes), `harvested` (big splash, bubbles, sparkles), `stocked` (splash, bubbles), `water_changed` (bubbles from the floor, splash at the spout).
  - Species look is `SPECIES_LOOK` (salmon → `fish_salmon`, `cruise`). Add a row per species until it moves to data (see suggested changes).
- **TanksView rules (TECH §5):** rebuilds only on world change or `structure_placed`/`structure_removed`; livestock events re-read their tank at once; slow drifts (growth, stress, murk) come from a round-robin of `REFRESH_PER_BATCH` (2) tanks per `ticks_advanced`. Boids run under `FISH_BUDGET` (360 fish per frame, count-based so `--fixed-fps` shots stay repeatable); schools take turns and simulate the time they waited (capped at 0.1 s). Tanks outside the camera frustum skip boids and effects.
- **M1-09 (map views):** `TanksView` is self-contained. Set `map_id` and add one under each map's view; it follows `SimDriver` itself. `WorldView` only gained the `Tanks` node in `world_view.tscn` (no script change).
- **M1-13 (inspector):** `TanksView.tank_view(id)` gives the drawn school; `condition_report` stays the source for numbers.
- **Debug args:** `--tank-fx=fed|harvested|stocked|water_changed [--tank-fx-at=<s>]` replays an effect on every tank once (shots can't see the sim's own events, which fire during scenario setup). `--no-tanks` hides all tank views (bench baseline).
- **Bench additions** (`tools/bench.ps1`, `BenchProbe`, `BenchReport`): `-NoVsync`, extra game args after the named ones (e.g. `--no-tanks`), and "Render GPU/CPU ms" rows (summed over the root viewport and every SubViewport, via `viewport_set_measure_render_time`).
- **Decisions** (small gaps, decided here):
  - **Effects are CPU-moved pixel sprites in one MultiMesh**, not GPUParticles3D (ART §7 says GPU particles). They draw 1–7 px palette shapes snapped to the pixel grid and fade with a 2 × 2 dither, so they look like the pixel art, and screenshots repeat exactly. Two layers: bubbles at `render_priority` −1 (the tank water tints them), the rest at 2 (over the glass). An idle `TankFx` costs nothing.
  - **Tank water:** `fog_density` 1.1 → 0.7, because juvenile salmon disappeared into the fog. Murk dithers toward `grass_dark` (Bayer 4 × 4) and makes the water nearly opaque, which also hides the fish.
  - **Inlet bubbles** on connected tanks only, so still water reads as still.
  - **Fish size by weight:** length grows with the cube root of the weight ratio, never under 0.34 so fry stay visible.
  - The model sits at its 2 m size in the 3 × 3 footprint, as in the G1 frame.
- **Gotchas.**
  - A headless run has no MultiMesh buffer (`multimesh.buffer` reads back empty), so tests check the CPU copy (`FishSchool.written_transform`).
  - `tools/style_lab.ps1` is broken on main: Boot now rejects `--camera` without `--scenario`, so the lab capture fails. Not fixed here.
  - The feeder hopper box on the tank rim (cream with a teal lid) reads like a bean's head peeking out of the water. That's in the model from M0-09 and in the G1 frame too; worth a look in M1-16.

---

### M1-03 · Crops core (sim)
Status: review · Branch: task/M1-03-crops-core · Workstream: FARM · Depends on: M0-03, M0-05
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
- [x] Tests:
  - rice matures in 2 days when flooded, and not at all when dry
  - cucumber gives 3 harvests in total, then the tile is empty (CONTENT §3 "yes (3 harvests)")
  - fertility drops 6 for rice and 10 for others
  - yield falls to 60% below 30 fertility

Evidence (2026-12-07):
- `tools/test.ps1`: 50 scripts, 414 tests, all pass (M1-03 adds 4 scripts, 29 tests). `tools/lint.ps1`: 215 scripts, no warnings. `test_balance_run.gd` now pins only the core CSV columns, since every new MetricSource (this one, M1-01's) appends columns.
- `tests/sim/test_crops.gd` (each acceptance bullet through real ticks): `test_rice_matures_in_2_days_when_flooded` (growing at 47 h, mature at 48 h), `test_rice_does_not_grow_at_all_when_dry` (3 dry days: growth 0, still seeds; flooded, then 2 days), `test_cucumber_gives_3_harvests_in_total_then_the_tile_is_empty` (16, 32, 48 cucumbers, then empty, harvest rejected, nothing regrows), `test_fertility_drops_6_for_rice_and_10_for_others` (94 / 90), `test_yield_falls_to_60_percent_below_30_fertility` (10 tiles at 29 give 24; at 30 give 40). Plus flood and moisture running out, the well, overripe after 1 day with the grade drop, events.
- `tests/sim/test_crop_commands.gd`: validation messages, seed cost 5 per tile, too few coins, paint + flood + plant in one tick, `take_output`, bunds, `tile_info`, soil memory, the new-game field, command-log round trip.
- `tests/integration/test_crops_save_ff.gd`: save → JSON → load gives an equal hash, and both worlds stay equal 31 game hours later with commands; fast-forward (30-minute steps) gives the same growth, water and stages as live ticks, and the same harvest (never more).
- `tools/balance.ps1 -Scenario crops -Days 3`: PASS, 72 rows. 85 tiles planted (425 c of seeds); 40 ready from hour 1, 76 once the rice matures at 48 h; the big paddy's flood runs out at 72 h (wet tiles 60 → 24).

Notes for next agent:
- **What exists.** `src/sim/crops/`: `CropSystem` (id `crops`, slot CROPS), `CropPlot` (state of one painted area), `CropGrowth` (the rules, pure functions), `CropSites` (which structures are plots and wells), the commands `PlantCropCommand`, `HarvestPlotCommand`, `WaterPlotCommand`, `FloodPaddyCommand`, `ClearCropCommand`, and `CropCommandArgs`. `src/core/exact_float.gd` (see Decisions). `src/debug/metrics/crop_metrics.gd`. `scenarios/crops.json`. `tests/support/crop_test_support.gd`.
- **Commands address a plot by any tile it covers**, not by entity id: `PlantCropCommand.new(&"farm", cell, &"rice"[, area])`, `HarvestPlotCommand.new(map, cell)`, `WaterPlotCommand.new(map, cell)`, `FloodPaddyCommand.new(map, cell)`, `ClearCropCommand.new(map, cell[, area])`. Log args: `{"map", "x", "y"}` plus `"crop"` and optional `"area": [x, y, w, h]`. Ids shift whenever someone adds a starting structure; tiles don't. `cmd.plot_id(world)` resolves the id.
- **Queries** (`CropSystem.of(world)`): `plots()`, `plots_on(map)`, `plot(id)`, `plot_at(world, map, cell)`, `tile_info(world, map, cell)` (crop, stage name, progress 0..1, water, wet, fertility, quality, harvests, bunds; for the M1-13 inspector), `count_tiles(world, map, id[, area])` → `{empty, planted, ready}`, `harvested(item = all)`, `take_output(world, id, item, max_qty) -> Array[ItemStack]`. Static: `CropSites.plot_id_at`, `plot_type_of`, `check_plot`, `well_feeds`, `is_well`.
- **Per-tile state** (`CropPlot`, arrays indexed row by row inside `rect`; `index_of(cell)`, `cell_of(i)`, `indices_in(area)`): `crop: Array[StringName]` (`&""` = empty), `stage: PackedByteArray` (`CropPlot.Stage` EMPTY, SEED, SPROUT, GROWING, MATURE, OVERRIPE; `STAGE_NAMES`), `growth_min`, `mature_min`, `water` (0..100: moisture on a field, water level on a paddy), `fertility` (0..100), `harvests`. Per plot: `id` (the painted area's entity), `map_id`, `def_id`, `plot_type` (`field`, `paddy`, ...), `rect`, `output: Array[ItemStack]`, `well_fed`, `is_wet(i)`, `is_ready(i)`, `bund_mask(cell)`, `count_stage(stage)`, `output_count(item)`.
- **Events** (entity = plot id, data always has `map`): `crop_planted` (crop, tiles, cost), `crop_harvested` (items as `ItemStack.to_dict()`, tiles, cleared, cells: `Array[Vector2i]`), `plot_watered`, `paddy_flooded`, `crop_cleared` (tiles), `crop_stages_changed` (tiles), `crop_matured` (tiles), `crop_overripe` (tiles), `plot_dried` (tiles), `crop_output_taken` (item, qty), `plot_removed` (lost: the output that was still in the plot).
- **For M1-04 (crop visuals).** Rebuild a plot's MultiMesh on `crop_stages_changed`, `crop_planted`, `crop_harvested` and `crop_cleared`. Sparkle on `crop_matured`. Use `crop_harvested.cells` for the pop and item arc. `bund_mask(cell)` gives the paddy walls as `BUND_NORTH|EAST|SOUTH|WEST` bits. **Bunds sit on tile edges**, around the outside of each paddy, so a 6 × 6 paddy has 36 plantable tiles; neighbouring paddies each keep their own wall. `water_paddy`: show it while `plot.is_paddy() and plot.water[i] > 0`. `scenarios/crops.json` (presets `default`, `paddy`, `fields`) has every stage at once: empty, seed (dry paddy), growing (rice), mature (cucumber, shiso). Stages lag the clock by up to 1.2 game minutes (each plot catches up every 10 ticks).
- **For M1-05 (items).** Harvests go to `plot.output` (stacks merged by item and grade). There's no cap and no freshness decay in the plot yet; produce should probably decay there like ambient storage once M1-05 has the rules. Take items with `CropSystem.take_output`. Removing a plot drops its output (reported in `plot_removed.lost`); M1-05 could turn that into loose crates.
- **For M1-06 (jobs).** Plant, harvest, water and flood jobs push the commands above with `plot.rect.position` (or the clicked tile). Find work with `count_tiles(...)["ready"]`, `plot.is_wet(i)`, `plot.well_fed`, and the `crop_matured` / `plot_dried` events. Validate first: a paddy rejects `WaterPlot`, a field rejects `FloodPaddy`, a well-fed field rejects `WaterPlot`.
- **Watering placeholders (until M2-03).** `WaterPlot` sets a field's moisture to 100; it falls to 0 over `field_moisture_hours` (24). `FloodPaddy` sets a paddy's water level to 100; it falls to 0 over `paddy_flood_hours` (72), so one flood carries one rice crop. A field (never a paddy) with a tile within `well_reach_tiles` (2) of a fresh-water source (`well_pump`) stays at 100; the starting field qualifies. A tile grows only while wet; a dry crop waits and never dies. The well has no tile cap. M2-03 should replace `CropPlot.well_fed` and the manual fills with its network demand.
- **Decisions** (small gaps, decided here).
  - **Plot type is data:** `BuildingDef.plot_type` (required for kind `plot`, one of `CropDef.PLOTS`); `field_plot` → field, `paddy_plot` → paddy. Herb boxes etc. water like fields until their task.
  - **New balance constants** (`crops` section, CONTENT §3 "Growth and watering"): `plot_start_fertility` 100, `field_moisture_hours` 24, `paddy_flood_hours` 72, `well_reach_tiles` 2, `stage_sprout_at` 0.15, `stage_growing_at` 0.5, `regrow_start_progress` 0.5, `overripe_after_hours` 24, `overripe_quality_hours` 48, `overripe_full_grade_min` 70.
  - **Regrow:** after a harvest a regrowing plant drops back to 50% (the growing stage), so cucumber gives harvests at 24 h, 36 h and 48 h. CONTENT has no regrow time; tune it with balance runs.
  - **Quality:** harvests are grade B, freshness 100. An overripe crop loses quality (100 → 0 over 48 h); below 70 its harvest is grade C. Yield isn't reduced.
  - **Yield rounding:** each plot keeps a fractional carry per item, so 60% yields add up exactly (4 × 0.6 per tile → 24 from 10 tiles), with no RNG.
  - **Fertility belongs to the ground:** removing a plot remembers its tiles' fertility, and a repainted plot starts from it, so repainting can't restore soil. Nothing restores fertility yet (fertilizer and nutrient water are M2/M3), and the rice nutrient bonus (+25%) is not applied until there's nutrient water (M2-03).
  - **`ClearCropCommand`** added (not in the card's list): without it, a shiso bed (regrows forever) could never be replanted.
  - **Fast-forward** uses the same model as live ticks (`CropGrowth.advance` is exact for any step length), so it grows exactly as live play and no FF efficiency factor applies: crops produce nothing without a harvest; the factor belongs where output is made (M4 staff model).
  - **ExactFloat (new in `src/core/`, additive):** Godot 4.7's JSON parser is not correctly rounded, so a 17-digit float can come back one ULP off (seen: growth `1811.1600000000458` loaded as `...456`), which broke save → load hash equality. M0-04's note that floats round-trip exactly holds only for values that happen to parse back. Crop state saves its accumulated floats as hex bytes (`ExactFloat.encode_array` / `decode_array`, which also read plain numbers). **M1-01 and any system with accumulated float state should do the same.**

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

- Orchestrator note (M0-10): the in-game coast steps tile by tile with small lit corner "teeth" and the shallows lack surf bands. Smooth the coast corners like `StyleLabShore` does in the style lab and match `docs/art/g1`. The small pale diamond in older overview screenshots was most likely the tile cursor (shots hide it since M0-10); check that it is gone. `PlaceholderTiles.build_mesh`/`build_material` are unused now; delete them.
Acceptance:
- [ ] Screenshot: a 6 × 6 paddy with mixed stages and a 4 × 4 cucumber field, at noon and at golden hour.
- [ ] Every stage is readable at the default zoom. The agent checks this.

Notes for next agent: —

---

### M1-05 · Items, storage and freshness
Status: review · Branch: task/M1-05-items-storage · Workstream: FARM · Depends on: M0-03
Read: GDD §8.5 · CONTENT §6

Build:
- Item stacks with type, quantity, grade and freshness.
- Freshness decays according to the storage type: ambient, cold or freezer. Spoiled items become compost (an item).
- Storage buildings: a shelf (ambient) and a cold storage unit (×0.25). Each has a capacity and per-item filters.
- An inventory query API for other systems (`count(item, min_grade, min_fresh)`, `take`, `put`).
- Placed loose items (crates on the ground) for the Owner and porters, until belts exist.

- Orchestrator note (M1-03, M1-01): harvests already sit in per-structure output buffers (`CropPlot.output`, and the tank's output from M1-01), made of the shared `ItemStack` (`src/sim/items/item_stack.gd`). Extend that class rather than replacing it, give those buffers produce and seafood decay, and make sure removing a plot or tank with items in it drops them as loose crates instead of losing them (R1: nothing is ever lost). Use `ExactFloat` for saved freshness values.
Acceptance:
- [x] Tests:
  - salmon portions reach 0 freshness after 24 game hours at ambient and 96 h in cold storage
  - grade steps at 70 and 40
  - no raw dish below 40
  - spoiled stock becomes compost
  - `take` and `put` respect capacity and filters
  - no item is duplicated or lost across save and load

Evidence (2026-12-07):
- `tools/test.ps1`: 62 scripts, 505 tests, all pass after merging main with M1-01 and M1-07 (M1-05 adds 3 scripts and 24 tests; 4 existing crop and livestock tests now read `output.stacks`, and the crop removal test now expects loose crates instead of a `lost` list). `tools/lint.ps1`: 258 scripts, no warnings.
- `tests/sim/test_freshness.gd`: `test_salmon_portions_reach_0_after_24_hours_ambient_and_96_hours_cold` (12 portions still there one tick before 24 h, compost at 24 h; cold at 75 after 24 h, compost at exactly 96 h), `test_grade_steps_at_70_and_40` (effective grade at 70 vs 69.99, never below C; `Step` at 70/69.99/40/39.99/0; `count(min_grade)` uses the effective grade), `test_no_raw_dish_below_40` (40 vs 39.99; a `take` with `min_fresh = freshness_raw_min` never returns old portions), `test_spoiled_stock_becomes_compost` (unit for unit, in place, even in a full shelf; `spoiled()` totals). Plus produce at half rate, dry goods and the freezer never decay, plot and tank outputs decay as ambient, fast-forward = live, the `items_spoiled` event.
- `tests/sim/test_storage.gd`: `test_put_respects_capacity_in_crates` (70 rice into a 6-crate shelf: 60 in, the caller keeps 10; mixed items by crate), `test_put_respects_filters` (`SetStorageFilterCommand`; items already inside stay and can be taken), roles (outputs take no puts, inputs give nothing, closed buffers do neither), least-fresh-first `take`, merging, `holders_at` for storage / plot output / tank output / loose crates by any tile, removing a storage or a tank drops its items as loose crates, empty piles disappear safely, `DebugSpawnItemsCommand` overflow.
- `tests/integration/test_storage_save.gd`: `test_no_item_is_duplicated_or_lost_across_save_and_load` (the `storage` scenario plus a plot output and a removed shelf, 25 h in: save → JSON → load gives an equal hash and the same units in every buffer, bit-exact freshness, filters kept; both worlds equal 80 h later, total units unchanged by spoilage). Determinism and a mid-run reload with filter and spawn commands.
- `tools/balance.ps1 -Scenario storage -Days 5`: PASS, 120 rows. Stock stays 122 units all run (nothing lost); raw-servable seafood 62 → 56 at 4 h (the aging portions pass 40) → 44 → 0 at 60 h (cold salmon below 40 at 57.6 h); spoiled 6 at 13.2 h, 18 at 24 h, 48 at 48 h (cucumbers on the shelf and on the ground), 92 at 96 h (cold salmon); compost = spoiled.

Notes for next agent:
- **What exists** (`src/sim/items/`): `ItemStack` (extended: `to_save_dict()` with ExactFloat freshness, `from_dict` reads both forms, `ItemStack.total(stacks)`), `Freshness` (the rules), `ItemBuffer` (the item holder), `ItemHolderSystem` (abstract base of systems that own buffers), `Inventory` (the API, static), `StorageSystem` (id `storage`, slot `LOGISTICS - 50`), `SetStorageFilterCommand`, `DebugSpawnItemsCommand`. `src/debug/metrics/storage_metrics.gd`. `scenarios/storage.json`. `tests/support/storage_test_support.gd`. Content: `BuildingDef.capacity` (crates, required for kind `storage`), a `storage` balance section (`crate_units`, `spoiled_item`), item `compost`.
- **The item holder.** Every place that holds items is an `ItemBuffer`: `owner_id` (structure entity), `map_id`, `cell` (the structure's origin or the pile's tile), `role` (`STORE` take+put, `OUTPUT` take only, `INPUT` put only, `LOOSE` take+put, no limit), `climate` (`ambient`/`cold`/`freezer`), `capacity` (crates, 0 = none), `filters` (item ids, empty = all), `stacks`, `closed` (set by the owner when its structure goes; Inventory then refuses it). Owner-side calls: `add(stack)` (no checks, merges stacks of the same item and grade within 1 freshness point, keeping the lower), `take(item, max, min_grade, min_fresh, balance)`, `take_all()`, `units(item)`, `items()`, `crates_used(cu)`, `room_for(item, cu)`, `stacks_to_save()` / `stacks_from_save()`, `to_dict()` / `from_dict()`.
- **Owning buffers (M1-08 machines, M1-17 dock and hatch).** `extends ItemHolderSystem` instead of `SimSystem` and override `item_buffers(structure_id) -> Array[ItemBuffer]` (in the order Inventory should try them, e.g. `[input, output]`) and `all_item_buffers()` (stable order). That is all: `Inventory` then finds them by tile, and `StorageSystem` ages them every tick in their `climate` (set the dock's buffer to `cold` for "chilled on the way"). Create buffers with `ItemBuffer.create(role, map, origin, structure_id, climate, capacity)`, save them yourself (`to_dict()` or `stacks_to_save()`), and when the structure is removed set `closed = true` and call `Inventory.drop_loose(world, map, cell, buffer.take_all(), id)` (R1). `CropSystem` and `LivestockSystem` now do exactly this (`CropPlot.output`, `TankState.output` are `ItemBuffer`s with role `OUTPUT`; their old `add_output`/`put_output`/`take_output`/`output_count` still work).
- **Inventory API** (static; `min_grade` is the effective grade, `min_fresh` the freshness): `count(world, buf, item, min_grade = 0, min_fresh = 0.0)`, `room(world, buf, item)`, `put(world, buf, stack) -> int` (moves what fits; `stack` keeps the rest), `take(world, buf, item, max_qty, min_grade, min_fresh) -> Array[ItemStack]` (least fresh first). By tile: `holders_at(world, map, cell)` (building-layer structure, then ground-layer plot, then the loose pile), `holder_at(..., role)`, `count_at`, `take_at`, `put_at` (never into loose piles), `drop_loose(world, map, cell, stacks, from_id)`. World: `all_buffers`, `buffers_on(world, map)`, `total_units(world, item)`.
- **StorageSystem queries:** `of(world)`, `storage(id)`, `stores()`, `stores_on(map)`, `storage_at(world, map, cell)` (also registers a storage placed earlier this tick), `loose_at(map, cell)`, `loose_on(map = all)`, `stock(world, map, item, min_grade, min_fresh)` (units in a map's storage buildings: the shack fridge for M1-11), `spoiled(item = all)`, `is_storage(world, def)`, `set_filter(world, id, items)`.
- **Commands** (map first, address by tile): `SetStorageFilterCommand.new(map, cell, items)` (log args `{map, x, y, items}`; empty = all; items inside stay), `DebugSpawnItemsCommand.new(map, cell, item, qty, grade = 1, freshness = 100)` (into the structure there up to capacity/filters, the rest as loose crates; scenarios use it).
- **Events:** `items_put` / `items_taken` (`Inventory.EVENT_*`, entity = owner, data `map, x, y, role, item, qty`; only for calls through Inventory, not owner-side `add`), `items_spoiled` (`Freshness.EVENT_SPOILED`, data `map, x, y, item, qty, into`), `items_dropped` (`StorageSystem.EVENT_DROPPED`, entity = the removed structure or 0, data `map, x, y, items`), `storage_filter_set` (data `map, items`). `plot_removed.lost` is now empty (the output became loose crates).
- **Freshness as built.** Loss per game minute = 100 / (hours × 60) with hours = 24 ambient, 96 cold (×0.25), × 0.5 for produce; `none` items and freezers don't decay. Effective grade = grade − 1 (not below C) under 70; under 40 `can_serve_raw` is false; at ≤ 0.000001 the stack becomes the same number of compost units (grade C) in the same buffer, ignoring capacity and filters. The stored `grade` never changes. `Freshness.step`, `effective_grade`, `can_serve_raw`, `hours_left(content, stack, climate)` (for the inspector), `loss_per_minute`, `decay_buffer`. Decay is linear, so fast-forward ages items exactly like live ticks (no FF factor: nothing is produced).
- **For M1-06 (hauling).** A haul job = `Inventory.take_at(world, map, from_cell, item, balance.crate_units)` when the porter picks up (one crate), the porter holds the stacks, then `Inventory.put_at(world, map, to_cell, stack)` per stack; anything left over goes back with `Inventory.drop_loose` at the porter's tile, never dropped silently. Find work with `Inventory.buffers_on(world, map)`: `OUTPUT` and `LOOSE` buffers with units are sources, `STORE`/`INPUT` buffers with `Inventory.room(...) > 0` are targets. Don't keep `ItemBuffer` references across ticks; look them up by tile (removed ones are `closed`).
- **For M1-08 (machines).** Input buffer: role `INPUT`, capacity in crates (or per-item room via filters); output buffer: role `OUTPUT`. When the output's `room_for` is 0, stop ("output full"). Machine outputs should inherit the inputs' lowest freshness (a fillet of 60-freshness salmon is 60) so freshness can't be laundered; decide and note it.
- **For M1-11 (kitchen).** Raw dishes: `count/take(..., min_fresh = balance.freshness_raw_min)`; quality uses `Freshness.effective_grade`. The shack fridge is a `fridge` storage on the shack map once M1-09 places it (4 crates, cold). Shari's `hold_hours` (3 h) is not modelled here: it needs an age per stack (or the warmer as its own buffer that wastes after 3 h); pass plate timeouts likewise belong to M1-11.
- **For M1-17 (dock and hatch).** Make the dock's buffer role `INPUT` (porters put) with capacity 30 crates and climate `cold`, the hatch's `OUTPUT` with 20 crates and climate `cold`; transfer whole crates with `buffer.take(item, crate_units)` + `buffer.add(...)` when `room_for` allows.
- **Decisions** (small gaps, decided here).
  - **Crate = 10 units of one item** (`crate_units`); capacity is in crates, per item rounded up. Needed so the Owner and porters don't haul one portion per trip; it also gives the CONTENT §5 dock (30 crates) and hatch (20 crates) a unit. A per-item crate size can come later.
  - **Storage numbers** (CONTENT §6 "Crates and storage"): shelf 2 × 1, 6 crates, 300 c; cold storage 2 × 2, 16 crates, 2,500 c, 10 c/h; fridge 1 × 1, 4 crates, 1,200 c, 3 c/h. Cold storage stays at `start` although CONTENT §10 lists it under L2 (no research yet).
  - **Grade penalty is derived, not stored**, so it never stacks; a C item stays C. Spoiled stock becomes compost unit for unit, grade C, in place. Compost is a `none`-decay item and is reachable through `balance.spoiled_item`.
  - **Loose crates** are one unlimited pile per tile, saved by `StorageSystem`; they don't block placement, and the view should draw ceil(units / 10) crates per pile. Empty piles are removed (and closed) at the end of each storage tick.
  - **Decay runs centrally** in `StorageSystem` over every `ItemHolderSystem`'s buffers every tick, so owners never forget it. Merging within 1 freshness point keeps the lower value, so merging never makes items fresher.
  - **Freezer:** the climate exists (no decay) but no freezer building yet (L4). "Raw dishes from frozen items drop one grade, except tuna" needs a `frozen` flag on stacks; not built.
  - **Not built (out of scope):** request/provide stock targets (M2-07), storage running costs being charged (M1-12 reads `running_cost_per_hour`), shari hold time (M1-11).
- **Gotchas.**
  - Save stacks with `to_save_dict()` (or `stacks_to_save()`), never `to_dict()`: freshness decays every tick and plain floats can come back one bit off (TECH §8).
  - A tank removed on the very first tick after a load drops its output at (0, 0) of its map: `TankState.output.cell` is set by the first rescan, not saved. Harmless today; save the cell if it matters.
  - `ItemHolderSystem` is abstract; `ScriptCatalog` skips it and registers its subclasses like any `SimSystem`.

---

### M1-06 · Jobs, staff and the Owner (sim)
Status: review · Branch: task/M1-06-jobs-staff · Workstream: SYS · Depends on: M0-05, M1-05
Read: GDD §6, §11 · TECH §4.4 · D4, D9

Build:
- A `JobBoard` with job kinds for M1: feed, harvest tank, plant, harvest plot, water or flood, haul, operate station, cook, serve, clear table, wash.
- `StaffSystem`: staff agents with a role, skills, a wage and a position. Assignment as in TECH §4.4.
- `AStarGrid2D` walkability fed from the grid, one path grid per map (TECH §4.4).
- **Maps:** each staff member is assigned to one map (`map_id`). The Owner moves between the farm and a restaurant through its door, taking the transfer time from CONTENT §1; a clicked job on another map sends the Owner there first.
- **The Owner** is a staff entity with every role:
  - Clicked jobs get priority 100.
  - With no clicked jobs, the Owner auto-picks jobs like any staff member. This is how the game works before the player has hired anyone.
- `HireStaff` command, with a fixed candidate list for M1 (the board comes in M2-14).
- Basic shifts: staff work during their hours and walk to the staff entrance afterwards.

- Orchestrator note (M1-07): feed the bean view through `CharacterSource`/`CharacterSnapshot` (TECH §4.4) and delete the M1-07 stubs (`stub_character_source.gd`, `stub_casts.gd`) once real staff exist. The stub walks at 1.6 tiles/s; put the real staff walk speed in data and CONTENT §1.
Acceptance:
- [x] Tests (`test_staff_core`, `test_job_producers`, `test_owner_crossing`; plus `test_staff_world`, `test_staff_fast_forward`, `test_staff_shifts`, `test_hire_staff`, `test_staff_save`):
  - the Owner does clicked jobs first
  - two staff never take the same job
  - unreachable jobs are skipped and flagged
  - a hired fish handler alone keeps a tank fed for 3 days
  - path requests stay under the per-tick cap
  - the Owner crosses from the farm to the shack for a clicked kitchen job and comes back

Notes for next agent:
- **Design:** `docs/handoff/design/M1-06_jobs_staff.md`, which is binding. It records every choice made here.
- **Classes** (`src/sim/staff/`):
  - `StaffSystem` (id `staff`, `TickOrder.JOBS`) owns the `JobBoard`, the `PathPlanner` (one `AStarGrid2D` `PathGrid` per map, at most `path_requests_per_tick` per tick) and the members.
  - Helpers: `StaffMovement` (walk, work, finish), `StaffTransfer` with `MapDoors` (the Owner crosses maps through the facade entry tile `BuildingDef.entry` and `MapDef.staff_entrance`), `StaffShifts` and `StaffFastForward`.
  - `JobProducers` posts jobs on its own every `scan_interval_ticks`: feed, auto-harvest at `auto_harvest_share` of market size, harvest, water, flood, and haul (OUTPUT/LOOSE → the nearest STORE, never the import hatch).
  - `JobWork` maps a job to its instant command, goal tiles, work time and effect. A haul has two legs (`StaffMember.leg`, `JobWork.CONTINUE`).
  - Commands: `QueueOwnerJobCommand` (the click, priority 100) and `HireStaffCommand` (the fixed six candidates).
- **Data:** `balance.staff` holds the walk speed (1.33 tiles/min), caps, intervals, shifts (farm 06:00–18:00; restaurant opening hours ±60 min), job priorities and work minutes, and the candidates. See CONTENT §1.
- **Nothing is lost.** Every path that loses a job drops the carried crates loose (`_drop_carry`). A failed drop leaves a loose pile, and the next scan hauls it.
- **`StaffSystem.auto_jobs`** (saved, on by default) toggles the producers. Tests of other systems that a busy Owner would disturb set it to false, with the comment `# M1-06: this test is about <X>, not the Owner's chores`.
- **Adding a job kind** (M1-08 `operate`, M1-11 `cook`/`serve`/`clear`/`wash`): give it a role in `Job.ROLE_FOR`, a priority and work time in `balance.staff`, a goal rule in `JobWork.goals` if the default (tiles around `target_id`) doesn't fit, and an effect in `JobWork.finish` (return `""` or a reason, and never lose items). Post it from your system or from `JobProducers`.
- **`operate`** has role `processor`, which nobody can hire in M1 (CONTENT has no wage for it), so the Owner operates the machines.
- **View:** `StaffCharacterSource` (`src/view/characters/`) feeds the bean view: `farmer` is shown as `farmhand`, and TRANSFER/OFF_SHIFT members are hidden. The M1-07 stub casts stay only for the `beans`, `stress_customers` and `shack` scenarios until M1-10 deletes them. Screenshot scenario: `scenarios/staff.json`.
- **Simplifications:**
  - feeding happens at the tank, with no walk to a shelf
  - fast-forward is aggregate (budget `ff_efficiency` × the step, no partial jobs, transfers finish at once)
  - there's one outdoor map, so interior↔interior trips go through it
  - `PathPlanner` only reacts to structure events, so a future terrain edit that changes walkability must rebuild the grid
  - there is no member removal yet; when it comes, drop the carry first

---

### M1-07 · Bean characters (view)
Status: review · Branch: task/M1-07-bean-characters · Workstream: VIEW + ART · Depends on: M0-09, M1-06 (stub the data if needed)
Read: ART §6, §8

Build:
- `CharacterView` with the procedural `bean_animator.gd`: walk, carry (crate over the head), work loops for chop, net, stir and plant, sit, eat, happy, impatient, bow, blink.
- Role accessories, and palette and hair variation driven by a seed per entity.
- Held-item display.
- Thought and speech bubbles (dish icon, clock, hearts, "!").
- Interpolated movement.

Acceptance:
- [x] A screenshot sequence shows the Owner walking, carrying and working, readable at the default zoom.
- [x] 300 beans in a `stress_customers` scenario (create it) hold 60 fps, or the agent writes up the bottleneck with a fix plan.

Evidence (2026-12-07, after merging main with M1-01 and M1-03):
- `tools/test.ps1`: 59 scripts, 481 tests, 7,221 asserts, all pass. M1-07 adds 4 scripts and 24 tests in `tests/view/`: `test_bean_look.gd` (seeded looks are stable, the role accessories, the triangle budget), `test_bean_animator.gd` (the poses, carry positions, a blink), `test_character_view.gd` (interpolation through `alpha`, filtering by map, rebuilds on revision, ground and seat height, held item, tool, bubble and work effects, turning, role change, a deterministic stub cast, the Owner's phases, 300 stress beans on distinct tiles), `test_bubble_icons.gd` (atlas cells, an icon for every dish, palette-only pixels). `tools/lint.ps1`: 246 checked, 0 failed.
- **Owner sequence** (`tools/screenshot.ps1 -Scenario beans -Camera owner -Sequence` with `--stub-ticks=<phase tick>`; the phase ticks are `StubCasts.OWNER_PHASES`). Frames are in `out/screens/m1-07/{walk,carry,chop,net,plant,bow}/beans_owner_f*.png`, close-ups in `close_carry/` and `close_chop/`. Contact sheets at the default zoom (camera size 22): `owner_move_default_zoom.png`, `owner_carry_default_zoom.png`, `owner_work_default_zoom.png`, `owner_bow_default_zoom.png`. At the default zoom the stride hop, the salmon crate held over the head, and the three work loops all read. Each work loop draws a pixel effect at the hands (chop sparks, a splash at the net, dirt at the seedling), because the body squash alone was too subtle at 1 px per texel.
- **300 beans** (`scenarios/stress_customers.json`; screenshots `out/screens/m1-07/stress_customers_{default,close}.png`). `tools/bench.ps1 -Scenario stress_customers` at 1920 × 1080 on an RTX 3080 and a Ryzen 5 3600 gave **60.0 fps average, 1% low 60.0**, with ticks at 0.017 ms. The monitor runs at 60 Hz, so vsync caps every scenario there. The report marks "OVER" only because the average is 59.99 against `>= 60`. With `--disable-vsync`, `empty` runs at 1,464 fps (0.68 ms) and `stress_customers` at **163 fps (6.1 ms, 1% low 144)**, against 110 fps (9.1 ms) before the sync rework in fc3707a. That is about 176 draw calls (Godot batches the bean meshes) and 590k primitives. Rendering is cheap; the cost was GDScript work per bean per frame. See the fix plan below for higher counts.

Notes for next agent:
- **Files** (`src/view/characters/`):
  - `CharacterView` (the node under `WorldView/Characters`)
  - `CharacterBean` (one bean)
  - `BeanAnimator` (the procedural poses)
  - `BeanLook` (seeded looks and the triangle budget)
  - `HeldItemModels`
  - `BubbleIcons` (the procedural pixel atlas)
  - `CharacterSnapshot` and `CharacterSource` (the data contract)
  - `StubCharacterSource` and `StubCasts` (**STUB**)

  Outside that folder: `assets/shaders/bean_bubble.gdshader`, the new hair, hats, accessories and `char_tool_*` models in `asset_src/blender/characters/bean.py` (rebuild with `tools/build_assets.ps1 -Only bean`), and `scenarios/beans.json` plus `scenarios/stress_customers.json`.
- **Data contract for M1-06 and M1-10.** Implement `CharacterSource`:
  - `characters_on(map_id) -> Array[CharacterSnapshot]`.
  - `revision() -> int`: bump it when a character is added or removed, or changes role or `map_id`. The view rebuilds its bean nodes only when the revision changes.

  The source owns the snapshots and updates them in place once per sim tick: call `begin_tick()` (copies `pos_curr` into `pos_prev`), then set the new state. `CharacterSnapshot` fields:
  - `id: int`, the entity id
  - `role: StringName`, one of `CharacterSnapshot.ROLES`: owner, farmhand, fish_handler, processor, porter, mechanic, cook, chef, server, dishwasher, customer
  - `map_id: StringName`
  - `pos_prev` and `pos_curr: Vector2`, in **tile space**: tile (x, y) is world (x, z), as in TECH §4.4
  - `facing: Vector2`: zero keeps the last heading; set it for work poses so the bean faces the station
  - `activity: StringName`, one of IDLE, WALK, WORK_CHOP, WORK_NET, WORK_STIR, WORK_PLANT, SIT, EAT, HAPPY, IMPATIENT, BOW
  - `held_item: StringName`: an item or dish id. Dishes (and `plate`) are carried as a plate at the belly; anything else as a crate over the head. Fish items get the salmon crate. `&""` means empty hands.
  - `bubble: StringName`, one of NONE, DISH, CLOCK, HEARTS, ALERT, GREET
  - `bubble_item: StringName`: the dish for a DISH bubble
  - `look_seed: int`: 0 means use `id`

  Walking is derived from `pos_prev != pos_curr`, so `activity` can stay IDLE while moving. Wire it up in `WorldView._show_characters`: replace the stub cast with the real source and keep `characters.set_source(...)`. `SimDriver.alpha` already drives the interpolation (`CharacterView.alpha_override` is for tests).
- **Delete the stubs when the sims land.** Remove `StubCharacterSource`, `StubCasts`, the `--stub-ticks` argument, `WorldView._stub_cast` and `_show_stub_props` (the stools and crates under `StubProps`). The `beans` and `stress_customers` scenarios then need real staff and customers seeded by commands. Until then, they are only view fixtures.
- **Map for jobs to poses.**
  - feed or harvest tank → WORK_NET
  - plant, water or flood → WORK_PLANT
  - fillet or cut → WORK_CHOP
  - cook or stir → WORK_STIR
  - haul → walk with `held_item`
  - serve → walk with the dish as `held_item`
  - waiting customer → SIT plus a DISH bubble, then a CLOCK bubble and IMPATIENT once patience runs low
  - eating → EAT
  - leaving happy → HAPPY plus HEARTS
  - greeting → BOW plus GREET
  - a job flagged unreachable → ALERT

  `SIT` and `EAT` lift the bean to the seat height (`CharacterBean.SEAT_HEIGHT` 0.46), so M1-09 and M1-10 should put the bean on the chair tile.
- **Decisions** (small gaps, decided here):
  - **Bubbles render inside the pixel viewport.** They are pixel-snapped billboards (`bean_bubble.gdshader`) with 1 texel per internal pixel, so they keep the pixel look and stay crisp at any `pixel_scale`. They use one shared material, so 300 bubbles cost nothing on the UI side. `depth_test_disabled` lets them draw over walls. A full-res overlay was rejected: it would need a per-frame projection for every bean and would look sharper than the art. Full-res text bubbles (e.g. "irasshaimase!") belong to the UI layer later, if wanted.
  - **The atlas is procedural pixel art** (`BubbleIcons`, 16 px cells, palette colours only), so adding a dish means adding a 16 × 16 pixel map in `ICONS`. Dishes without an icon fall back to a generic plate.
  - **Looks** come from a local `RandomNumberGenerator` seeded with `hash(look_seed or id)`. The Owner always has hair; customers get an optional hat, glasses and bag. Roles get fixed accessories from `BeanLook.ROLE_ACCESSORIES` (owner: coat; farmhand: straw hat; fish handler: cap and boots; processor and cook: bandana and apron; chef: hachimaki and apron; server: vest; porter: backpack; mechanic: cap; dishwasher: apron). Every bean stays under 1,500 triangles: extras are dropped first.
  - **Walk speed** in the stub is 1.6 tiles/s. M1-06 owns the real number (see suggested doc changes).
- **Performance, and the fix plan if the counts grow.**
  - Today, per bean per frame: one body transform, a turn only when the heading changed, a refresh only when the state changed, and the ground height cached per tile. 300 beans cost about 2.7 ms of script per frame.
  - Next steps, cheapest first:
    1. Animate only the beans on screen (frustum check on the cached position).
    2. Update half the idle or seated beans per frame when there are more than 200.
    3. Hide bubbles and effects when zoomed out beyond about size 30.
    4. If M3 needs 1,000+ beans, move seated customers to a MultiMesh per body part, with the bob in the vertex shader (TECH §5).

---

### M1-08 · Processing v1 (machine framework)
Status: review · Branch: task/M1-08-machines · Workstream: FARM · Depends on: M1-05, M1-06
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
- [x] Tests: recipe timing, buffer limits, a full output stops production without losing items, and the operator requirement (`tests/sim/test_machines.gd`, `tests/sim/test_machine_staff.gd`).
- [~] Screenshot: `scenarios/machines.json` (`out/screens/machines_default.png`, `machines_wide.png`): the fillet station working (no icon) with the Owner at it, the rice mill with the no-staff triangle, an empty station with the no-input triangle. *Both working at once* needs two operators, and in M1 only the Owner operates (the processor role has no wage and can't be hired, design §3). The output-full octagon is checked in `tests/view/test_machine_view.gd`, since no debug command fills a machine output.

Notes for next agent:
- Design: `docs/handoff/design/M1-08_machines.md`. Code: `src/sim/machines/` (`MachineState`, `MachineSystem` with lifecycle, buffers, batches and save, `MachineRules` with status, `output_fits` and the adjacent pull), the operate jobs and feed hauls in `src/sim/staff/job_producers.gd`, and `JobWork` (OPERATE, `to_role`).
- Every `MachineDef` with a recipe group is a machine, the shack's kitchen stations included, and they already get feed hauls (from the hatch, the fridge or loose crates) and operate jobs. M1-11 replaces `pick_recipe` for the assemblers (see `docs/handoff/design/M1-11_kitchen.md`).
- **Feed hauls:** sources are STORE, OUTPUT and LOOSE (the nearest one, by owner id). One pile gets one haul (`Job.key` is kind, target, cell and item), and feed hauls are scanned before storage hauls, so a pile next to a hungry machine feeds it first.
- **Output room:** `output_fits` counts the crates of the whole batch (chance outputs at full qty) and the filters. `ItemBuffer` roles: others may put into INPUT and take from OUTPUT, never the reverse; the machine uses `input.take` and `output.add`.
- **Status order (design §2):** WORKING, OUTPUT_FULL, NO_INPUT, NO_STAFF (runnable, with an unreserved operate job), IDLE.
- **Interface for M2-04 ports:** belts use `Inventory.put` into `input` and `Inventory.take` from `output` through `holders_at` (both at the machine origin). No new interface is needed.
- **Data decision:** `fillet_station` has 8 output crates (one fish fills 3–4), noted in CONTENT §4. Operate priority is 45 (`staff.job_priority`).
- **View:** `src/view/machines/machine_view.gd` (`Machines` node under FarmMap); the models come from `asset_src/blender/farm_machines/farm_machines.py` (fillet 764 tris, mill 1184); the icons are `assets/icons/ui/status_*.svg` (circle, triangle, octagon). The kitchen stations stay drawn by `InteriorFurniture`; M1-11 gives them icons.
- **Known gap:** no `debug_fill_machine_output` command exists, so a scenario can't show the octagon.

---

### M1-09 · Restaurant interior map and map switching
Status: review · Branch: task/M1-09-interior-map · Workstream: RESTO + VIEW · Depends on: M0-05, M0-09
Read: GDD §7.2, §9.1 · TECH §4.1, §5 (maps in the view, interior walls) · D4 · ART §4a

Build:
- The **shack interior map** (`&"shack"`, kind `interior`, 16 × 12) in `data/map.json`, created by the new-game generator next to the farm map. Its start contents come from CONTENT §13: import hatch, rice cooker, nigiri and maki stations, pass, wash station, waste bin, a 4-seat counter, one table for 2, a fridge, and the front door.
- Interior placement on the same grid and command path as the farm (commands carry `map_id`). Floor and wall styles are paintable. The outer walls are fixed by the room size.
- Restaurant entity data keyed by map id: name, opening hours, menu reference.
- The shack **facade** on the farm map (already placed by M0-05 with `interior_map: "shack"`): clicking it opens the shack map.
- **Map switching in the view:** a map tab bar plus the `M` key (farm ↔ last restaurant). One `MapView` root per map; only the active one renders. The camera remembers its position per map.
- **Interior walls:** the two walls facing the camera render as 0.5 m stubs, and they follow camera rotation.
- `RenameRestaurant` and `SetOpeningHours` commands.
- Data: add the interior pieces from CONTENT §5 that M1 needs (pass, wash station, waste bin, table for 2) to `data/buildings.json`. The import hatch and export dock defs come with M1-17.

Acceptance:
- [x] Tests: a new game has both maps; a placement on the shack map never touches farm tiles; both maps tick while the view shows either; the opening-hours state at boundary times.
- [x] Screenshot: the shack interior from all 4 camera rotations, floor fully readable. Screenshot: the farm with the shack facade, then the switch to the interior.

Evidence (2026-12-07, after merging main with M1-05):
- `tools/test.ps1`: 66 scripts, 535 tests, all pass. `tools/lint.ps1`: no warnings.
- `tests/sim/test_interior_map.gd`: both maps exist in a new game; the CONTENT §13 start pieces; 6 seats; the door in the south wall; the hatch site kept free; `test_a_placement_on_the_shack_never_touches_farm_tiles` (a pass at (3, 8) on the shack leaves every farm layer and structure unchanged, and a farm placement leaves the shack unchanged); interior placement rules (floor only, walls only for the door); the room's fixed pieces can't be removed; save round trip.
- `tests/sim/test_restaurant.gd`: defaults (name from map.json, balance opening hours, start menu, start floor styles); `test_opening_hours_at_their_boundaries` (10:59 closed, 11:00 open + `restaurant_opened`, 14:29 open, 14:30 closed + `restaurant_closed`, 16:59/17:00, 21:59/22:00, 23:59, 00:00); `SetOpeningHours` and its rejections; `RenameRestaurant`; floor and wall painting; validation never registers state; commands on tick 0 and the command-log round trip; save round trip; fast-forward = live.
- `tests/view/test_map_switching.gd` (main scene): one MapView root in the tree, the cursor and camera bounds follow; the start layout is drawn; the camera is remembered per map; `M` toggles farm <-> last restaurant; clicking the facade opens the shack; near walls follow the camera (stubs on the camera side at steps 0 and 2); `test_every_map_ticks_whichever_is_shown` (a farm command applies and the shack opens at 11:30 while the shack is shown; a shack command applies and the shack closes at 14:30 while the farm is shown; the room then draws the new piece); the shown room's rig follows the clock; the tab bar lists, switches, follows `M` and renames; every surface swatch is in the palette.
- Screenshots (`tools/screenshot.ps1 -Scenario shack -Camera <preset>`): `out/screens/shack_shack.png`, `shack_shack_r1.png`, `shack_shack_r2.png`, `shack_shack_r3.png` (all 4 rotations; the two near walls are 0.5 m stubs, the door is a gap in the stub or a dark doorway with a noren in the full wall), `shack_kitchen.png` (close-up of the line), `shack_shack_2100.png` (night: lamp pools over the tables and the pass), `shack_farm.png` (the facade on the farm, still a placeholder box), `out/screens/switch/shack_farm.png` (same farm preset plus `--map-switch`: the shack after pressing M). Compared with `docs/art/g1/g1b_kitchen_overview_px3.png` and `_night_px3.png`: same warm wood room with cream plaster over a wood wainscot and a dark rail, stone checker kitchen and board dining floor, plinth and the plum void; the room is larger (16 x 12 vs the frame's ~12 x 8) so it reads sparser, has no windows, lanterns or plants yet (decor), and the noon plaster is lighter than the frame's golden hour.

Notes for next agent:
- **What exists.**
  - Content: `data/surfaces.json` (new table: floor and wall styles, `SurfaceDef`, exactly one `default` per kind), `MapDef.start_surface_*` (`start_surfaces` in map.json, interiors only), `BuildingDef.fixed` (can't be removed), new building kinds `pass`, `wash`, `waste`, `door`. Buildings: `pass` 3 x 1, `wash_station` 2 x 1, `waste_bin` 1 x 1, `table_2` 3 x 1 (2 seats), `door` 1 x 1 (wall terrain, fixed); `counter` 4 x 2, `fridge` 1 x 1; machines `nigiri_station` and `maki_station` 2 x 1, `rice_cooker` 1 x 1. MapContentChecks: a facade's `interior_map` must name an interior map.
  - Map `shack` (map.json): 16 x 12, a wall ring around a 14 x 10 floor; back wall = north (y 0), front door at (12, 11) in the south wall. Zones `kitchen` [1,1,14,3], `dining` [1,4,14,7], `import_hatch` [2,0,2,1]. Every piece faces south at rotation 0.
  - Sim (`src/sim/restaurant/`): `RestaurantSystem` (id `restaurant`, order `TickOrder.RESTAURANT`): one `RestaurantState` per interior map (`map_id`, `name`, `opening_hours: Array[TimeWindow]`, `menu: Array[StringName]`, `is_open`, `surfaces`). Statics: `of`, `peek(world, map)` (read without registering), `is_open_now(world, map)`, `surface_at(world, map, cell)`. Events `restaurant_opened` / `restaurant_closed` (data `map`, `time`), `restaurant_renamed`, `opening_hours_changed`, `surface_painted`. Commands (map first): `RenameRestaurantCommand(map, name)` (1-32 chars), `SetOpeningHoursCommand(map, windows)` (at most 4, no overlap, empty = closed all day), `PaintSurfaceCommand(map, surface, rect)` (floor styles on floor tiles, wall styles on wall tiles). `RestaurantHours` has the time helpers (`is_open`, `parse_time`, `to_text`).
  - View (`src/view/maps/`): `MapView` (base), `FarmMapView` (the `FarmMap` node of world_view.tscn: day/night rig, terrain, structures, characters, sea, stub props), `InteriorMapView` (`InteriorLightRig`, `InteriorRoom`, `InteriorFurniture`, its own `CharacterView`), `MapSwitcher`, `InteriorLayout` (floor rect, painted cells, wall segments; `near_sides(yaw)`), `PaletteBoxes` (palette-UV box meshes, `src/view/common/`). `InteriorFurniture.LOOKS`/`LAMPS` say which models and lamps each def gets; unknown defs get a box.
  - **Map API** (WorldView): `active_map()`, `show_map(id) -> bool`, `toggle_map()`, `last_restaurant()`, `map_view(id)`, `open_structure_at(tile) -> bool`, `signal map_changed(map_id)`. `M` = input action `map_switch`. Scenario camera presets with `"map": "shack"` show that map; `--map-switch` presses M once after start. `MapTabBar` (`src/ui/`) sits under Main's UI layer.
  - Scenario `shack` (presets `shack`, `shack_r1`..`r3`, `kitchen`, `farm`) and the stub cast `shack` in `StubCasts` (3 cooks at the line, a server carrying nigiri, 4 customers, one bowing at the door).
- **For M1-17 (hatch).** The hatch site is zone `import_hatch` [2, 0, 2, 1] in the north wall; its output tiles (2-3, 1) and the 4-tile belt row (2-5, 1) are free. Make the hatch def like `door`: `"terrain": ["wall"]`, `"fixed": true`, and place it in `start_structures`; add it to `InteriorFurniture.LOOKS` (the `kitchen_import_hatch` model exists) and, if the wall should open, teach `InteriorRoom` a gap like the door's (`InteriorLayout.Segment.door`).
- **For M1-10 (customers).** Customers enter by the door at (12, 11) and step in at (12, 10). Seats: `table_2` at (9, 7) (stools 0.95 m either side of its centre, facing the table), the counter at (2, 5) (4 stools 0.6 m south of the footprint centre, facing north). Use `RestaurantSystem.is_open_now` or the open/close events; closing should let seated guests finish. Replace the `shack` stub cast (StubCasts) with the real source; seated beans go on the stool positions (CharacterBean adds the seat height).
- **For M1-11 (kitchen).** `pass` (8, 3) 3 x 1, servers pick up from the south side; `wash_station` (13, 1), `waste_bin` (12, 1), `fridge` (1, 1) (M1-05: 4 crates cold), `rice_cooker` (7, 1), `nigiri_station` (8, 1), `maki_station` (10, 1); cooks stand on row 2. The menu is `RestaurantState.menu` (start-unlocked dishes); there is no menu command yet.
- **For M1-13 (HUD).** The tab bar is minimal (washi paper buttons at the top left); restyle or replace it, keep `bind(world_view)`. Rename / hours / paint commands exist for the inspector; there is no build-menu entry for painting yet. Alerts that name a map can call `show_map`.
- **Decisions** (small gaps, decided here).
  - Interior = 16 x 12 **including** a 1-tile wall ring (14 x 10 floor); walls are terrain `wall`, drawn by `InteriorRoom` 2.7 m high (stubs 0.5 m), not as structures.
  - Floor and wall styles are a content table (`surfaces`) painted per tile; all free and start-unlocked until CONTENT prices them (decor, M2+). Defaults: `wood_boards` floor, `plaster` wall; the kitchen starts with `stone_tiles`.
  - The door is a fixed building on a wall tile, not for sale. Pass, wash station and waste bin have CONTENT §5 prices; counter and table_2 have none in CONTENT and stay unbuildable (no cost).
  - The CONTENT §13 "4-tile belt" is not placed (belts are M2-04); its tiles are left free.
  - Restaurants are created lazily for every interior map (`_sync` / `ensure`), defaults from the MapDef and the balance opening hours.
  - The interior camera starts at the room's centre at ortho size 14 (whole room with walls on a 16:9 screen).
  - The shared toon parameters (glow, rim) belong to whichever rig is shown; WorldView re-applies the hour on every switch.
- **Not built.** Interior expansion (bigger rooms), the facade model (the farm still draws a placeholder box) and its name sign, a menu command, wall decor (windows, lanterns, plants: decor tasks), clicking an alert to jump maps (M1-13).

---

### M1-10 · Customers v1
Status: review · Branch: task/M1-10-customers · Workstream: RESTO · Depends on: M1-06, M1-09
Read: GDD §9.7 · CONTENT §8 (office, local, family) · TECH §4.5

Build:
- The arrival generator. The reputation and style factors are fixed at 1 for now.
- Groups spawn at the restaurant's front door on its interior map (the street outside is not simulated).
- The customer FSM: arrive, queue with patience, seat at the counter or a table, order (picking from the menu by preference and budget; the order becomes a ticket), wait for the server, eat, pay, review score, leave.
- Satisfaction from wait time, quality, freshness, price and variety.
- Review records are stored. The feed comes in M3-07.
- Events for the view: thought bubbles, a happy hop, an impatient puff.

Acceptance:
- [x] Integration test: with 4 counter seats and 2 table seats and an always-stocked pass (stub), about 6 groups arrive per hour at lunch and every group either eats or leaves after its patience runs out.
- [x] No customer is stuck for more than 2 game hours. A watchdog test enforces this.
- [x] Screenshot of a lunch rush with a queue at the door.

Notes for next agent:
- **Design:** `docs/handoff/design/M1-10_customers.md`. Reports: `docs/handoff/reports/P04a.md`, `P04b.md`, `P04c.md`.
- **Code:**
  - sim in `src/sim/restaurant/customers/`
  - `CustomerFlow` (arrivals, the stub pass, the watchdog, close, `spawn`, `serve`, `has_room`, `oldest_ticket`) and `CustomerStates` (the per-group FSM)
  - `CustomerSeating`, `CustomerArrivals`, `CustomerMenu`, `CustomerSatisfaction`, `CustomerWalk`
  - view: `CustomerCharacterSource` and `PeopleCharacterSource` (staff plus guests) in `src/view/characters/`
- **Acceptance tests:**
  - `tests/integration/test_customers_lunch.gd`: stub pass at 5 min, seeds 5/7/11; 10–16 groups between 11:30 and 13:30 (about 6 per hour); every arrival ends with an outcome; `stuck == 0`; the watchdog bound holds
  - `test_customers_save_ff.gd`: save mid-rush gives an equal hash; FF arrivals are within 50–150% of live; FF replays its own minutes
  - the screenshots: `lunch_rush` (`SHOT_WARMUP=0`), with 3 guests queued at the door, the table pair waiting with dish bubbles, and the office parties walking to the counter
- **FF timing:** the clock already reads the **end** of the step when a system fast-forwards, and `world.tick` doesn't move inside the 1-minute sub-steps. So restaurant timers count minutes themselves (`wait_min`, `state_min`), never ticks.
- **Perf:** `RestaurantSystem` caches the entry tile, the queue line and a per-group seating memo, and reads each event once. Without those, the livestock 24-day catch-up test went from 578 ms to over 2 s; it's now about 1.3 s of its 2 s budget. M1-11's kitchen runs in the same sub-steps, so watch it.
- **For M1-11:**
  - `CustomerFlow.serve(world, map, ticket, quality, freshness)` is the seam; `r.tickets` holds the open tickets, oldest first, and `r.sold_out` is read by ordering
  - the stub pass (`debug_stub_pass`) stays a debug tool
  - `debug_spawn_customers` and `debug_set_arrivals` exist
- **Decision:** a one-tick burst of spawns turns away the groups that don't fit the 6-tile queue line (the same rule as natural arrivals).

---

### M1-11 · Kitchen v1, the pass and servers
Status: in-progress · Branch: task/M1-11-kitchen · Workstream: RESTO · Depends on: M1-08, M1-10, M1-17
Read: GDD §9.3, §9.4 · CONTENT §5, §7 (salmon nigiri, kappa maki) · TECH §4.5 · D16

This is the **manual rung** of the kitchen line. Belts inside the kitchen come with M2-04 and M2-08.

Build:
- Tickets and line demand (TECH §4.5): orders create tickets; `demand[dish]` = open tickets − matching plates on the pass.
- Kitchen stations as M1-08 machines with ports on the interior map: the rice cooker (batches into the warmer, 3 h hold, waste after), the nigiri station and the maki station. Stations need a cook (the Owner or a cook) and pick the highest-demand recipe they can make.
- Kitchen haul jobs: a cook or porter carries crates from the import hatch buffer to station inputs, and finished plates to the **pass** (6 slots).
- **Servers:** serve jobs (pass → table or counter seat) and clear jobs (table → wash station). The Owner can do both.
- The wash station and a clean-plate count; no clean plates slows the pass and raises an alert event.
- Dish quality = ingredient grade × freshness × equipment tier × cook skill.
- A sold-out state when no input can make the dish.
- Data: `tamago_nigiri` moves to K1 (CONTENT §7, it now needs the mixer and oven), so remove it from the M1 start menu in `data/dishes.json`.
- Stale prep and pass timeouts (CONTENT §6) go to the waste bin.

- Orchestrator note (M1-05): the 3-hour shari hold needs an age per stack, or the rice warmer as its own buffer with a timer. M1-05 left this for you. Machine and station buffers should be `ItemBuffer`s owned by an `ItemHolderSystem` (TECH §3.2).
Acceptance:
- [ ] Integration test: from a stocked import hatch, 50 orders are served with correct ingredient deductions and quality math.
- [ ] Expired rice and stale pass plates are wasted and counted.
- [ ] A sold-out dish is skipped by customers and lowers their satisfaction.
- [ ] With 1 cook and 1 server, average ticket time at lunch stays under 15 game minutes in the test layout.

Notes for next agent: —

---

### M1-12 · Economy v1 and supplier
Status: review · Branch: task/M1-12-economy · Workstream: SYS · Depends on: M1-05
Read: GDD §12 · CONTENT §11

Build:
- The coins ledger with categories.
- Wages (daily) and running costs (hourly).
- Building costs deducted on placement, with a refund of 50% on removal.
- The supplier: a `BuyFromSupplier` command, and delivery to the import hatch (ingredients) or the farm supply crate (fry, seeds, feed) after a 30 game-minute lead time, carried by a supplier van bean.
- The co-op loan baseline: coins can go negative down to the credit limit, and purchases are blocked at the limit.
- A daily profit-and-loss record.

- Orchestrator note (M1-01): replace `FeedTankCommand`'s placeholder (it buys pellets on the spot at the supplier price) with real feed from storage or a supplier order.
Acceptance:
- [x] Tests: the ledger sums match, the credit limit blocks purchases but not wages, and supplier deliveries arrive on time (`tests/sim/test_economy.gd`, `test_supplier.gd`, `tests/integration/test_economy_save.gd`).

Notes for next agent:
- **Files** (`src/sim/economy/`):
  - `WalletSystem` (kept its M0-05 name and id `wallet`; now owns the coins and the `Ledger`). Static helpers: `balance`, `credit_limit`, `available`, `can_afford`, `purchase_block` (the player-facing reason), `spend`, `add` (never refuses; optional `day` for midnight charges).
  - `Ledger`: totals per category, the latest 200 entries, daily profit and loss for the latest 30 days (`day_income`, `day_costs`, `day_profit` = operating, capital moves excluded, `day_net`). Categories are listed in CONTENT §14. `Ledger.category_of(reason)` maps command ids to categories.
  - `EconomySystem`: hourly running costs (sum of `running_cost_per_hour` of every placed structure), daily wages and daily interest on debt, all charged from the clock's `hour_started` and `day_started` events, so fast-forward charges the same. Midnight charges belong to the day that ended.
  - `SupplierSystem`, `SupplierOrder`, `SupplyTarget`, `BuyFromSupplierCommand`: orders are paid at once, a van arrives after `supplier_lead_minutes` (250 ticks), goods unload into the buffers `SupplyTarget` resolves. A full or missing target keeps the order pending (state `waiting`), retries every tick, and pushes `supplier_blocked` every game hour. Nothing is lost or refunded.
  - `RemoveStructureCommand` refunds 50% (`refund_fraction`; painted areas per tile). Placement and painting already charged; they now go through `WalletSystem.purchase_block`, so the credit limit applies everywhere (buildings, land, fry, seeds, supplier).
  - `FeedTankCommand` no longer buys on the spot: it takes the species' feed item from the storages, then the loose crates, of the tank's map (`No feed_pellet in storage ...` if none). The `livestock` scenario spawns a pile of pellets; `LivestockTestSupport.stock_salmon` drops one.
- **Data:** `balance.json` economy keys (`credit_limit` 5,000, `credit_interest_per_day` 0.02, `refund_fraction`, `supplier_lead_minutes`, `supplier_max_units`, `import_hatch_def`, `ledger_days`, `ledger_entries`) and a new `wages` section (`wage_per_day` by role, `wage_skill_step`; `BalanceDef.wage_for(role, skill)`). `supplier.json` entries got `dest` (`hatch` or `farm`; only the feed pellet is `farm`). All numbers are in CONTENT §14, which I added (CONTENT had no wage, credit or lead-time numbers besides the 30 minutes).
- **M1-17 plugs the import hatch in** by adding a placeable with the id in `balance.economy.import_hatch_def` (`import_hatch`) whose structure has an `ItemBuffer` reachable through `Inventory.holders_at(world, map, structure.origin)` (any role but OUTPUT, not loose). `SupplyTarget.buffers` picks it first for `dest: hatch` items and falls back to farm storage when the hatch is missing or full. No code change in the supplier is needed. Fry and seeds are still bought on the spot by `StockFryCommand` and `PlantCropCommand` (they aren't items), at the CONTENT price.
- **M1-06 plugs wages in** by giving `StaffSystem` a method `daily_wages(world: SimWorld) -> int` (any registered system with that method is summed by `EconomySystem.total_daily_wages`); use `world.content.balance().wage_for(role, skill)` per staff member (the Owner pays 0). Add new roles to `BalanceDef.WAGE_ROLES` and `data/balance.json`. `tests/support/fake_payroll_system.gd` is the stand-in used in tests.
- **The supplier van bean** is view only: the sim pushes `supplier_dispatched` (data has `arrive_tick`, `lead_ticks`), `supplier_arrived`, `supplier_delivered` and `supplier_blocked` with the order id as entity. A `CharacterSource` should emit one van snapshot per order in `SupplierSystem.orders()` (position from `ordered_tick` to `arrive_tick` along the road to `SupplyTarget.gate(...)`; standing at the gate while `state == waiting`). No character is built here.
- **Decisions and gotchas.**
  - Starting structures have running costs now (well pump 5 c and shack fridge 3 c an hour), so an unattended `empty` scenario loses 192 c a day. Tests that pinned the balance were updated.
  - Refunds use `PlacedStructure.paid` (coins actually paid, saved only when > 0; old saves read 0), so starting pieces refund nothing.
  - The new game places a free `supply_crate` (2 x 1, 8 crates, `data/map.json` start structure at 60,130 beside the road). `SupplyTarget` fills it first for farm orders (`balance.supply_crate_def`), then other farm storage. If everything is full the order waits and `supplier_blocked` repeats hourly.
  - Wages and running costs can push the balance below the credit limit; purchases stay blocked until it recovers (D10: no game over).
  - `supplier_blocked` fires only when a step lands exactly on an hour multiple of the first failure, so 30-minute fast-forward steps may skip it; the order itself stays pending.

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

- Orchestrator note (M1-01): ask for confirmation before removing a stocked tank (its fish are lost with a `fish_lost` event). The inspector can use `LivestockSystem.condition_report` and `CropSystem.tile_info`.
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
- A **default rule stub**: "restock fry after harvest", plus the export dock's minimum-stock **auto-haul** (porter jobs from farm storage to the export dock) and the kitchen's auto-haul (cook jobs from the import hatch to the stations). The full rules system arrives in M2-10, so keep this as plain building behavior.
- A **supplier auto-buy fallback** with a spending cap per day (GDD §14), delivering to the import hatch. It's on by default.
- The `slice` scenario: a competent player's setup at hour 1 (2 salmon tanks with auto-feeders, a rice paddy, the fillet station, the rice mill, the export dock, a fish handler, a porter, a cook, a server, and the shack serving 2 dishes).
- Balance metrics registered: coins, income by dish, customers served and lost, satisfaction, stock levels, idle staff percentage.

- Orchestrator note (M1-01): the new-game tank isn't connected to water until the player builds the sea intake. Stocking it first leads to stress within hours and losses over about two days. Judge whether that's too harsh for the first 10 minutes (Notebook goal order, a warning before stocking, or a pre-built intake), and record the choice.
Acceptance:
- [ ] `tools/balance.ps1 -Scenario slice -Days 3` passes with no input: profit > 0 every day, no stall (the dish-served rate never drops to 0 during opening hours), no fish losses.
- [ ] The pacing check for the 10-minute and 30-minute rows in CONTENT §12, done by an agent playing through the start with the console, is reported in the card.

Notes for next agent: —

---

### M1-17 · Export dock and import hatch (sim)
Status: review · Branch: task/M1-17-dock-hatch (sim), task/M1-17-dock-view (view) · Workstream: FARM + RESTO · Depends on: M0-05, M1-05, M1-09
Read: GDD §8.5 · CONTENT §5 (farm logistics pieces) · TECH §4.3 (export dock → import hatch) · D19

Build:
- The **export dock** (farm map, 3 × 2): a storage with a buffer, a `link` to one restaurant map, and a throughput (crates per game minute, from data). It accepts crates like any storage (porters now, belts and drones later).
- The **import hatch** (interior map, fixed in the back wall): a buffer with output ports. Until belts exist, cooks and porters take from it.
- The transfer: each tick, move up to `throughput × dt` crates dock → hatch while the hatch has room, with a fractional accumulator. Freshness keeps decaying at the chilled rate on the way.
- The **return chute**: waste-bin contents and leftovers go hatch → the dock's return bay on the farm, where they are compost input.
- The pre-built dock linked to the shack in the new-game generator.
- Events for the view: crate sent, crate arrived.

Acceptance:
- [x] Tests: throughput matches data within 1% over a game hour; a full hatch backs the dock up and nothing is lost; returns reach the farm; save and load mid-transfer keeps every crate; determinism holds.
- [x] Screenshot pair: crates sliding into the dock chute on the farm, and arriving at the hatch in the shack. (`scenarios/dock.json`, cameras `default` and `hatch`; shoot with `--warmup-ticks=0`.)

Notes for next agent:
- **Done: sim and view.** The screenshot pair is checked. Shoot `scenarios/dock.json` with `--warmup-ticks=0` (`tools/screenshot.ps1` warms up 200 ticks by default). The 20-crate hatch fills about 5 game minutes in, and the traffic stops after that until the kitchen draws from it.
- **View.**
  - `DockView` (`src/view/logistics/dock_view.gd`, the `Docks` node under `FarmMap` in `world_view.tscn`) draws each `export_dock` with the `logistics_export_dock` model. Up to 6 inbox crates sit on its deck. On `crate_sent`, a crate slides into the chute over 0.8 s, with at most 8 in flight.
  - `StructurePlaceholders` skips the dock through `DockView.draws`.
  - `HatchView` (`src/view/logistics/hatch_view.gd`, mounted by `InteriorMapView` as `Hatch`) sits at the hatch origin. It stacks up to 4 crates of its stock on the output tiles (2–3, 1). On `crate_arrived`, a crate slides out of the opening over 0.6 s.
  - The hatch model comes from `InteriorFurniture.LOOKS` (z +0.42, so its frame sits in the back wall at z 1.0; the floor starts at row 1).
  - Both views listen to `SimDriver.ticks_advanced` and don't poll.
  - Tests: `tests/view/test_dock_view.gd`.
- **`DockSystem.dock_at(world, map, cell)`** registers the docks of a world no tick has run in yet, like `StorageSystem.storage_at`. Before it, `debug_spawn_items` at the dock in a scenario landed loose, because commands run before the system's first sync. Anything that writes to a dock tile before the first tick should call it.
- **Not done here:** the shack's facade on the farm is still a placeholder box (no exterior model yet), and the hatch wall has no cut-out gap (the model covers it).
- **Content.**
  - `BuildingDef.KINDS` has `export_dock` and `import_hatch`. `STORAGE_KINDS` lists the kinds that must state a climate and a crate capacity.
  - New fields: `throughput_per_min` (crates per game minute) and `return_capacity` (crates).
  - Dock: 3 × 2, cold, 30 crates, 4 crates/min, return bay 20, 3,000 c, 5 c/h.
  - Hatch: 2 × 1, on wall terrain, fixed, cold, 20 crates, return chute 20 (a placeholder, noted in CONTENT §5).
  - The new game has the dock at farm (85, 151), linked to `shack` through `interior_map`, and the hatch at shack (2, 0).
  - `MapContentChecks.LINKING_KINDS` allows a restaurant or an export dock to carry `interior_map`.
- **`DockSystem`** (`src/sim/logistics/dock_system.gd`, id `&"docks"`, slot `TickOrder.LOGISTICS`) owns `DockState` and `HatchState` and syncs them from the grid on the first tick and from structure events. Its buffers:

  | Buffer | Role | Who uses it |
  |---|---|---|
  | dock `inbox` | INPUT | porters and belts put crates in |
  | dock `return_bay` | OUTPUT | a haul source on the farm |
  | hatch `stock` | STORE | the kitchen's supply; the supplier delivers here |
  | hatch `returns` | INPUT | hidden from tile lookups, so the supplier never fills it; reach it with `hatch_returns(world, map)` |
- **Transfer.**
  - Each tick the accumulator gains `throughput × dt`, and every whole unit moves one crate (at most `crate_units` of one item) while the hatch has room.
  - When nothing can move, the accumulator is capped at 1, so a blocked dock doesn't bank a burst.
  - Returns use the same rule at the same rate.
  - Fast-forward uses the same math, so it never moves more than live.
  - Events: `crate_sent`, `crate_arrived`, `return_sent` and `return_arrived`. Data includes `item` and `qty` (the units actually moved).
- **Removal.** A removed dock or hatch drops everything it held as loose crates at its origin (nothing is lost, GDD §14).
- **Running costs** at the start are now 13 c/h (pump 5, fridge 3, dock 5). Tests that pin coins after N hours use that figure.
- **For M1-06 (hauling).** Haul targets are STORE buffers, so the hatch stock would qualify. Exclude it, so kitchen hauls don't loop back into it. The dock's `inbox` is INPUT and gets filled by stock rules later (M1-15).
- **Tests:** `tests/sim/test_docks.gd` and `tests/integration/test_docks_save.gd`. The supplier tests fill the hatch first (`_fill_hatch`) to exercise the farm fallback.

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
