# Content and starting numbers

These are **starting values**. They get copied into `data/*.json` and are then tuned with `tools/balance.ps1` against the pacing targets in §12. When you change a number in data, update it here too, or mark the row "tuned, see data".

Units: time is in **game time**, money in **coins (c)**, and food in **portions**. One portion is the amount of an ingredient that one plate uses.

## 1. Time and global constants
| Constant | Value |
|---|---|
| Sim tick | 10 Hz real time at 1×; each tick is 0.12 game minutes |
| One game day | 20 real minutes at 1× (one game hour is 50 real seconds) |
| Week | 7 days. Weekends (days 6–7) have different demand curves |
| Season (M5) | 7 days. A year is 28 days, about 9.3 real hours |
| Default opening hours | 11:00–14:30 and 17:00–22:00 |
| Owner map transfer | 2 game minutes through a restaurant door |
| Staff walking speed | 1.33 tiles per game minute (1.6 tiles per real second at 1×) |
| Path requests | At most 20 served per tick; the rest wait in a queue |
| Farm shift | 06:00–18:00. Restaurant staff: one hour before opening to one hour after closing |
| Work times | Feed 2 min, harvest a tank 10 min, water or flood 3 min, plant or harvest 0.5 min per tile, haul 0.5 min per pickup and per drop. Each skill level above 1 works 10% faster |
| Job priorities | Clicked (Owner) 100, feed 60, harvest 50, water and flood 40, operate (machine, M1-08) 45, haul 30 |
| Auto-harvest | Staff harvest a tank once half its fish are at market size (only those fish) |
| Speeds | Pause, 1×, 2×, 4× |
| Starting coins | 20,000 c |
| Offline catch-up | On; capped at 8 real hours; efficiency factor 0.85 (TECH §7) |

## 2. Species
Tank capacities are for a **round tank (2 × 2)** unless noted. "Grow" means days from fry to market size at perfect conditions.

| id | Name (JP) | Water | Ideal °C | Grow (d) | Capacity | Portions per fish | By-products | Feed per fish per day | Fry cost | Unlock | Quirk |
|---|---|---|---|---|---|---|---|---|---|---|---|
| salmon | Salmon (*sake*) | salt | 8–14 | 3 | 20 | 12 | 2 scraps; 30% of fish give 3 roe | 1 pellet | 60 | start | Needs high oxygen |
| mackerel | Mackerel (*saba*) | salt | 12–20 | 2 | 30 | 6 | 1 scrap | 0.6 pellet | 25 | A1 | Raw dishes need curing |
| shrimp | Shrimp (*ebi*) | brackish | 24–30 | 1.5 | 200 | 0.2 (5 shrimp per portion) | Shells → compost | 0.05 pellet | 2 | A1 | Huge schools; cheap |
| sea_bream | Sea bream (*madai*) | salt | 16–24 | 3.5 | 18 | 10 | 2 scraps | 0.8 pellet | 70 | A2 | Spring *shun* |
| yellowtail | Yellowtail (*hamachi*) | salt | 18–26 | 4 | 12 | 16 | 3 scraps | 1.2 pellet | 120 | A2 | Winter *shun* |
| scallop | Scallop (*hotate*) | salt, unfiltered | 5–15 | 4 | 150 (or sea pen nets) | 0.25 | Shells | none (needs plankton: clarity < 0.6) | 3 | A2 | Cleans nearby water |
| squid | Squid (*ika*) | salt | 10–18 | 2.5 | 25 | 6 | Ink (cosmetic) | 0.6 pellet | 40 | A3 | |
| octopus | Octopus (*tako*) | salt | 12–20 | 4 | 6 | 14 | — | 1 pellet | 200 | A3 | Escapes without a tank lid |
| eel | Eel (*unagi*) | fresh | 20–28 | 5 | 30 (raceway) | 4 | 1 scrap | 0.6 pellet | 150 | A3 | Can't be bred until A5 |
| sea_urchin | Sea urchin (*uni*) | salt | 8–16 | 5 | 80 | 0.5 | Shells | 0.1 kelp | 15 | A4 | Eats kelp |
| tuna | Bluefin tuna (*maguro*) | salt | 16–24 | 14 | 6 per ocean pen (10 × 10) | 120, split into akami, chutoro and otoro by marbling | 20 scraps | 8 pellet | 2,500 | A6 + 4★ | Endgame; tuna-cutting show |
| koi | Koi (ornamental) | fresh | 15–25 | 4 | 10 | — | — | 0.3 pellet | 80 | H3 | Sells for 400; display tanks |
| goldfish | Goldfish (ornamental) | fresh | 18–24 | 2 | 30 | — | — | 0.1 pellet | 10 | H3 | Sells for 60 |
| glowfin | Glowfin tetra (ornamental, fictional) | fresh | 24–28 | 2 | 60 | — | — | 0.05 pellet | 5 | H3 | Glows at night (emissive) |

Need tolerances:
- **Temperature:** inside the ideal range, condition is 1.0. It falls linearly to 0.4 at 5 °C outside the range, and to 0 beyond that.
- **Oxygen:** salmon and tuna need ≥ 7 mg/L. Other species need ≥ 5.
- **Nutrients:** keep below 60 (on a 0–100 scale).

Weights (added in M1-01, `species.json`): a salmon fry weighs **0.1 kg** and a market-size salmon **4 kg**. Fish stop growing at market size. Other species get their weights when they are added.

Livestock model (added in M1-01; `balance.json`, section `livestock`). Rates are per game hour.

| Group | Constant | Value |
|---|---|---|
| Needs | Oxygen condition reaches 0 at this many mg/L below the species minimum (linear) | 3 |
| | Nutrient condition reaches 0 at this many points above the species maximum (linear) | 30 |
| | Clarity: condition 1 at or above, falling linearly to 0.5 at clarity 0 | 0.4 |
| | Salinity: water type must match the species | else condition 0 |
| | Condition multiplier cap (ideal water with plain pellets gives 1.0) | 1.2 |
| | Hunger counts as a fully unmet need after this long without feed | 24 h |
| Stress, health | Stress gained per hour when needs are fully unmet (scaled by how unmet) | 0.25 |
| | Stress lost per hour while every need is met | 0.1 |
| | `stress_warning` fires at stress | 0.1 |
| | Health falls above stress | 0.5 |
| | Health lost per hour at stress 1 | 0.2 |
| | Health regained per hour (stress under 0.5, not sick) | 0.05 |
| Losses (GDD §8.2) | Low-health threshold / window before any deaths | 20% / 2 h |
| | Largest loss per hour (at health 0; scales with how far under 20%) | 5% of the cohort |
| Sickness | Can start below health 0.5 with pathogens above 0.3, at a chance per hour of | 10% |
| | Extra health lost per hour while sick (ends when pathogens fall back under 0.3) | 0.1 |
| Growth, quality | Spread of growth rates inside a cohort (so a partial harvest by size can pick) | ±5% |
| | Capacity reference volume (the round tank) | 2 m³ |
| | Tank feed hopper | 40 units |
| | Grade from lifetime average condition × feed quality: B / A / S at | 0.85 / 1.05 / 1.15 (C below) |
| | Fast-forward growth multiplier (§1 catch-up factor) | 0.85 |
| Water placeholder (until M2-01) | Sea water temperature / still-air temperature | 12 °C / 18 °C |
| | Source oxygen (and still-water saturation) | 9 mg/L |
| | Clarity of sea water / well water | 0.8 / 1.0 |
| | Still water's temperature and oxygen drift toward the air, per hour | 6% |
| | Oxygen used per hour per kg of fish per m³ | 0.0126 mg/L |
| | Nutrients added per feed unit eaten, per m³ | 20 |
| | Clarity lost per feed unit eaten, per m³ | 0.15 |
| | Pathogens gained per hour at nutrients 100 | 0.1 |
| | Share of the water replaced by a manual water change | 50% |

With these numbers a full round tank of 20 market-size salmon fed from a sea intake settles near 13 °C, 7.6 mg/L oxygen, nutrients 28, clarity 0.59 and pathogens 0.09, so ideal conditions hold for the whole 3-day grow-out. A tank with no water source passes nutrients 60 within about 7 hours of feeding 20 fish.

## 3. Crops
| id | Plot | Water | Grow (d) | Yield per tile | Regrows | Use | Unlock |
|---|---|---|---|---|---|---|---|
| rice | Paddy | Flooded fresh; nutrient bonus +25% | 2 | 6 paddy rice | no | Mill → rice + bran | start |
| cucumber | Field | Moist | 1 | 4 | yes (3 harvests) | Maki, salad | start |
| shiso | Field or herb box | Moist | 1 | 6 | yes | Garnish (sashimi) | start |
| scallion | Field | Moist | 1 | 4 | yes | Gunkan, rolls | Ag1 |
| ginger | Field | Moist | 3 | 3 | no | Pickled → *gari* | Ag1 |
| daikon | Field | Moist | 2 | 2 | no | Garnish, pickles | Ag1 |
| soybean | Field | Moist | 2 | 4 | no | Edamame, soy sauce, miso | Ag2 |
| sesame | Field | Dry is fine | 2 | 3 | no | Rolls, salad | Ag2 |
| nori | Sea lines | Sea | 2 | 5 wet nori | yes | Nori press → sheets | Ag2 |
| kelp | Sea lines | Sea | 3 | 4 | yes | Dashi, urchin feed | Ag3 |
| wakame | Sea lines | Sea | 2 | 4 | yes | Miso soup, seaweed salad | Ag3 |
| avocado | Orchard (2 × 2 tree) | Moist | 6 to mature, then fruits every 2 | 6 per tree | yes | Rolls | Ag3 |
| wasabi | Stream bed | Flowing fresh, 10–15 °C | 6 | 2 | no | Fresh-grated wasabi (premium) | Ag4 |
| tea | Hill rows | Moist | 4 to mature, then leaves every 1 | 3 | yes | Green tea (*agari*) | Ag4 |

Fertility: each harvest costs 10 (rice 6). Fertilizer restores 25 per unit per tile. Nutrient-rich irrigation restores 2 per day. Below 30 fertility, yield drops to 60%. New ground starts at 100. Fertility belongs to the tile, so removing and repainting a plot keeps it.

Growth and watering (added in M1-03; `balance.json` section `crops`):

| Constant | Value |
|---|---|
| Growth | A crop grows only while its tile is wet (moist field, flooded paddy). "Dry is fine" crops always grow. A dry crop waits; it never dies |
| Stages | seed below 15% growth, sprout from 15%, growing from 50%, mature at 100%, overripe 24 game hours after maturing |
| Overripe | Quality falls from 100 to 0 over 48 game hours. Harvests below quality 70 drop one grade (B → C). The yield stays |
| Regrowing crops | After a harvest the plant drops back to 50% growth (the growing stage), so later harvests come at half the grow time |
| Harvest grade | B, with freshness 100 |
| Placeholder watering (until M2-03) | Watering a field by hand keeps it moist for 24 game hours. Flooding a paddy by hand lasts 72 game hours. A field within 2 tiles of a well pump stays moist. Paddies are never filled by the well |

## 4. Farm machines and recipes
Times are in game minutes unless marked d (days). "Op" means it needs a worker at tier 1.

| Machine | Size | Recipe | Time | Op | Running cost per hour | Cost | Unlock |
|---|---|---|---|---|---|---|---|
| Fillet station | 2×1 | 1 fish → species portions + by-products | 10 per fish | yes | 0 | 1,500 | start |
| Filleting machine | 3×2 | same | 4 per fish | no | 40 | 9,000 | A2 |
| Rice mill | 2×2 | 10 paddy rice → 8 rice + 2 bran | 30 | yes (tier 2 no) | 20 | 3,000 | start |
| Feed mill | 2×2 | 4 bran + 2 scraps → 10 pellets | 30 | no | 20 | 4,000 | A1 |
| Composter | 2×2 | 10 organic waste → 4 fertilizer | 240 | no | 0 | 1,200 | Ag1 |
| Salt pan | 3×3 | Sea water (network) → 2 salt | 360, sunlight only | no | 0 | 2,000 | Ag2 |
| Vinegar cellar | 3×3 | 10 rice → 10 rice vinegar | 3 d | no | 10 | 6,000 | K1 |
| Soy brewery | 3×3 | 10 soybean + 4 salt → 10 soy sauce | 4 d | no | 10 | 8,000 | K2 |
| Miso vat | 2×2 | 6 soybean + 3 rice + 3 salt → 10 miso | 3 d | no | 5 | 5,000 | K2 |
| Nori press and dryer | 3×2 | 5 wet nori → 10 nori sheets | 60 | yes (tier 2 no) | 15 | 5,000 | Ag2 |
| Pickling station | 2×1 | 3 ginger + 1 vinegar → 6 gari · 2 daikon + 1 vinegar + 1 salt → 6 pickles · 4 mackerel + 1 vinegar + 1 salt → 4 cured mackerel | 120 | no | 5 | 2,500 | K1 |
| Roe curer | 1×1 | 3 roe + 1 soy sauce + 1 salt → 3 ikura | 120 | no | 5 | 2,000 | K2 |
| Tare kettle | 1×1 | 2 soy sauce + 1 mirin + 1 sugar → 6 tare | 60 | no | 5 | 2,000 | K3 |
| Auto-feeder | 1×1 on a tank | Pellet hopper (40) → feeds the tank on a schedule or by appetite | — | no | 2 | 800 | A1 |
| Harvest pump | 1×1 on a tank | Moves harvested fish to its output port | 5 per fish | no | 10 | 3,500 | A2 |
| Planter rail cart | Rail | Plants the plots beside the rail | 1 per tile | no | 8 | 4,000 | Ag3 |
| Harvester rail cart | Rail | Harvests the plots beside the rail | 1 per tile | no | 10 | 6,000 | Ag4 |

Machine buffers: 4 crates in, 4 crates out unless a machine says otherwise (M1-08). The fillet station has 8 output crates: one fish fills 3 to 4 crates (portions, scraps, roe).

Water devices:

| Device | Effect | Cost | Running cost per hour |
|---|---|---|---|
| Well pump | +40 L/min, fresh, 12 °C | 1,500 | 5 |
| Sea intake | +120 L/min, salt, seasonal temperature, plankton | 3,000 | 10 |
| Filter | Clarity +0.4, plankton −80% | 1,500 | 5 |
| Aerator | Oxygen +3 mg/L | 1,000 | 5 |
| Heater or chiller | Toward a set temperature, ±8 °C max | 3,000 | 25 |
| Salt mixer or desalinator | Toward a set salinity | 4,000 | 20 |
| Biofilter | Nutrients −40% | 4,000 | 5 |
| UV sterilizer | Pathogens −90% | 5,000 | 15 |
| Settling pond (4×4) | Nutrients −15% | 500 | 0 |

Containers:

| Container | Volume | Draw | Cost |
|---|---|---|---|
| Round tank | 2 m³ | 10 L/min | 4,000 |
| Raceway | 6 m³ | 30 L/min | 7,000 |
| Dug pond | 8 m³ | 0 (rain) or 10 | 1,500 |
| Sea pen | — | Sea water, no pump | 10,000 |
| Ocean pen | — | Sea water, no pump | 60,000 |

Pipes cost 20 per tile. Belts cost 30 per tile at tier 1 and 80 at tier 2.

Footprints (set in M0-05, see `data/buildings.json`): round tank 3 × 3, well pump 1 × 1, sea intake 1 × 1 (on shallow tiles), the shack facade 6 × 5. A land plot (32 × 32) costs 5,000 and must border land you own. Painting fields and paddies is free for now (tune in M1-03 if needed).

## 5. Restaurant kitchen, serving and logistics pieces
Kitchen pieces sit on a restaurant's interior map (GDD §9.3). Every processing piece has belt ports (D8). A **station** needs a cook (Op = yes); its automatic **machine** version replaces it later and keeps the same ports and footprint. Times are in game minutes.

| Piece | Recipe or role | Time | Op | Cost | Unlock |
|---|---|---|---|---|---|
| Import hatch | Fixed in the back wall. 20-crate buffer, 1 output port (2 at L4). Return chute built in | — | no | free | start |
| Pass | 6 plate slots; servers pick up here | — | no | 1,000 | start |
| Rice cooker and warmer | 2 rice + 1 vinegar → 10 sushi rice (*shari*); holds 3 game hours | 40 | yes (start) | 2,000 | start |
| Nigiri station | Assembles nigiri and gunkan plates from neta + shari (+ nori) | 1.5 per plate | yes | 2,500 | start |
| Maki station | Assembles maki and temaki | 2 per plate | yes | 2,500 | start |
| Mixer | 2 egg + 1 sugar → 4 tamago mix | 5 | yes | 2,000 | K1 |
| Oven | 2 tamago mix → 8 tamago slices (omelet) | 15 | no | 3,000 | K1 |
| Slicer | Sashimi plates, platters, salads | 1 per plate | yes | 2,500 | K1 |
| Torch and grill | Aburi, unagi | 3 | yes | 3,000 | K1 |
| Fryer | Tempura | 3 | yes | 3,500 | K3 |
| Soup pot | 1 miso + 1 wakame + 1 kelp → 10 bowls | 30 | yes | 2,000 | K2 |
| Tea urn | 1 tea → 20 cups | 20 | no | 800 | Ag4 |
| Wasabi grater | 1 wasabi → 8 servings (premium garnish) | 5 | yes | 500 | Ag4 |
| Nigiri assembler | Automatic nigiri station | 0.75 per plate | no | 12,000 | K3 |
| Maki roller | Automatic maki station | 1 per plate | no | 15,000 | K4 |
| Auto slicer | Automatic slicer | 0.5 per plate | no | 12,000 | K4 |
| Waste bin | Collects stale prep and leftovers; empties through the return chute | — | no | 200 | start |
| Wash station | Washes dishes (staffed) | 0.5 per plate | yes | 1,000 | start |
| Dishwasher | Automatic wash station | — | no | 6,000 | H1 |
| Serving robot (+ dock) | Carries up to 3 plates pass → table; 1.2 tiles/s | — | no | 8,000 | H1 |
| Table conveyor | Per tile; ends at a table group | — | no | 400 per tile | H3 |
| Kaiten loop | Per tile; tier 1 runs at 0.08 m/s; seats along the outside | — | no | 400 per tile | H4 |

Kitchen numbers (M1-11, `data/balance.json` section `kitchen`):

| Number | Value | Meaning |
|---|---|---|
| `pass_slots` | 6 | Plate slots on the pass (CONTENT §5 above; the pass building can carry its own later) |
| `start_clean_plates` | 24 | Clean plates a restaurant starts with (pick) |
| `wash_minutes_per_plate` | 0.5 | Wash station time per plate (CONTENT §5 above) |
| `wash_batch` | 6 | Plates one wash job washes (pick) |
| `clear_batch` | 4 | Dirty plates one clear trip carries (pick) |
| `station_stock_units` | 10 | A station input is fed up to this many units of each ingredient its menu dishes use |
| `shari_target` | 20 | The rice cooker runs while the shari on the map is below this (pick) |
| `prep_lead_minutes` | 60 | It also needs the restaurant open, or opening within this many minutes |
| `pass_stale_minutes` | 15 | CONTENT §6: after this on the pass a plate drops one freshness step |
| `pass_waste_minutes` | 45 | CONTENT §6: after this on the pass the plate is wasted |
| `cook_skill_quality_step` | 0.05 | Plate quality per cook skill level above 1 |
| `station_tier_quality` | 1.0 | Equipment tier factor of a tier-1 station |
| `waste_bin_crates` | 2 | The waste bin's buffer (crates of compost) |

The three kitchen stations are operated by a cook (`operator_role: cook`); the rice cooker's cook loads it for `operator_minutes` 2, then it runs the remaining 38 minutes alone (CONTENT gives no number: a pick).

Farm logistics pieces (GDD §8.5):

| Piece | Size | Role | Cost | Running cost per hour | Unlock |
|---|---|---|---|---|---|
| Export dock | 3 × 2 | 30-crate buffer; sends 4 crates per game minute to its linked import hatch (8 at L4); return bay of 20 | 3,000 (the first one is pre-built) | 5 | start |
| Drone hub | 2 × 2 | 3 drones; radius 24 tiles; drones fly 3 tiles/s and carry 1 crate | 8,000 | 15 | L3 |
| Extra drone | — | +1 drone at a hub (max 8) | 1,500 | 2 | L3 |
| Drone upgrade | — | Speed 5 tiles/s, radius 40 | 6,000 per hub | +5 | L5 |

The import hatch's return chute holds 20 crates (placeholder, M1-17); returns travel at the linked dock's throughput.

Interior footprints (set in M1-09, see `data/buildings.json` and `data/machines.json`): pass 3 × 1, wash station 2 × 1, waste bin 1 × 1, pantry fridge 1 × 1, nigiri and maki stations 2 × 1, rice cooker 1 × 1, table for 2 3 × 1 (with its chairs), counter 4 × 2 (with 4 stools). The counter and the table for 2 have no price yet, so they can't be built; they come with the starting shack. The door is a fixed building on a wall tile.

Restaurant interior: starts at 16 × 12 tiles, counting the 1-tile wall ring (so the floor is 14 × 10). Expansions add 4 tiles of depth or width for 5,000 / 10,000 / 20,000 (max 32 × 24).

## 6. Items and freshness
- **Raw seafood portions:** freshness starts at 100.

  | Storage | Time to reach 0 |
  |---|---|
  | Ambient | 24 game hours |
  | Cold storage | 96 game hours |
  | Freezer | Never (doesn't decay) |
  | *Ikesu* (live) | Always 100 until the fish is used |

- **Freshness thresholds:**

  | Freshness | Effect |
  |---|---|
  | ≥ 70 | No penalty |
  | 40–69 | −1 grade |
  | < 40 | Can't be served raw (cooked dishes or feed only) |
  | 0 | Spoiled → compost |
- **Produce:** loses 50% as fast as seafood. **Dry goods** (rice, salt, sheets, liquids): no decay.
- **Sushi rice:** must be used within 3 game hours of cooking, or it is wasted.
- **Kaiten plates:** removed after 30 game minutes on the loop (configurable from 15 to 60).
- **Plates on the pass:** after 15 game minutes the plate drops one freshness step; after 45 it goes to the waste bin.
- **Grades:** C, B, A, S. Price and satisfaction multipliers are 0.8, 1.0, 1.15 and 1.35.
- **Spoiled → compost (M1-05):** at 0 freshness a stack turns into the same number of **compost** units where it lies (storage, output buffer or loose crates), even if that storage is full or filtered. Compost doesn't decay; from Ag1 it is the composter's organic waste. `balance.json` `spoiled_item`.
- **Where items decay (M1-05):** storage buildings at their climate; harvest outputs of plots and tanks, loose crates on the ground and (later) machine buffers at ambient.

### Crates and storage (added by M1-05)
- **Crate:** 10 units of one item type (`balance.json` `crate_units`). Storage capacity is counted in crates, so a 6-crate shelf holds 60 rice, or 30 rice and 30 cucumbers. Porters and drones carry one crate; belts carry one crate per slot (D15).

| Storage | Size | Climate | Capacity (crates) | Cost | Running cost per hour | Unlock |
|---|---|---|---|---|---|---|
| Storage shelf | 2 × 1 | Ambient | 6 | 300 | 0 | start |
| Supply crate (M1-12) | 2 × 1 | Ambient | 8 | 150 (one is free at the start) | 0 | start |
| Cold storage | 2 × 2 | Cold (×0.25 decay) | 16 | 2,500 | 10 | start (§10 lists it under L2; it moves there once research exists) |
| Pantry fridge (restaurant) | 1 × 1 | Cold (×0.25 decay) | 4 | 1,200 | 3 | start |

Every storage has per-item filters (empty = accepts everything). **Loose crates** on the ground have no limit and decay as ambient; a removed storage, plot or tank leaves its items there.

## 7. Dishes
Kaiten **plate tiers** (used once the kaiten loop is built; table and counter orders use the dish's own price):

| Plate color | Price |
|---|---|
| White | 120 |
| Blue | 180 |
| Green | 240 |
| Red | 360 |
| Gold | 600 |
| Black | 900 |

On the kaiten loop, a dish's price snaps to the nearest tier. "Base" is the suggested price for one plate (2 pieces of nigiri, or 6 pieces of maki).

| id | Dish | Ingredients | Station | Base | Tags | Unlock |
|---|---|---|---|---|---|---|
| salmon_nigiri | Salmon nigiri | salmon, shari | Nigiri | 240 | raw, popular, kid | start |
| kappa_maki | Cucumber roll | cucumber, nori, shari | Maki | 120 | veg, cheap, kid | start |
| salmon_sashimi | Salmon sashimi | 2 salmon, shiso, daikon* | Slicer | 380 | raw, premium | K1 |
| aburi_salmon | Seared salmon nigiri | salmon, shari | Torch | 280 | seared, popular | K1 |
| tamago_nigiri | Sweet omelet nigiri | tamago slice (Mixer → Oven), shari | Nigiri | 140 | cooked, kid | K1 |
| ebi_nigiri | Shrimp nigiri | shrimp, shari | Nigiri | 180 | cooked, kid | A1 |
| shime_saba | Cured mackerel nigiri | cured mackerel, shari | Nigiri | 200 | traditional | A1 + K1 |
| madai_nigiri | Sea bream nigiri | sea bream, shari | Nigiri | 300 | traditional, spring | A2 |
| hamachi_nigiri | Yellowtail nigiri | yellowtail, shari | Nigiri | 340 | popular, winter | A2 |
| hotate_nigiri | Scallop nigiri | scallop, shari | Nigiri | 360 | premium | A2 |
| ika_nigiri | Squid nigiri | squid, shari | Nigiri | 200 | traditional | A3 |
| tako_nigiri | Octopus nigiri | octopus, shari | Nigiri | 220 | cooked, traditional | A3 |
| unagi_nigiri | Grilled eel nigiri | eel, tare, shari | Torch | 420 | cooked, premium | A3 + K3 |
| unadon | Eel rice bowl | 2 eel, tare, shari | Torch | 900 | cooked, premium, table | A3 + K3 |
| ikura_gunkan | Salmon roe gunkan | ikura, nori, shari | Nigiri | 420 | premium, photogenic | K2 |
| uni_gunkan | Sea urchin gunkan | urchin, nori, shari | Nigiri | 680 | luxury, photogenic | A4 |
| salmon_avocado_roll | Salmon avocado roll | salmon, avocado, nori, shari | Maki | 320 | western, students | Ag3 |
| spicy_salmon_roll | Spicy salmon roll | salmon, chili mayo†, scallion, nori, shari | Maki | 330 | western, spicy | Ag1 |
| seaside_roll | Seaside roll | shrimp, avocado, cucumber, sesame, nori, shari | Maki | 340 | western, photogenic | Ag3 |
| ebi_tempura_roll | Shrimp tempura roll | shrimp, flour†, cucumber, nori, shari | Fryer → Maki | 360 | cooked, western | K3 |
| temaki | Salmon cucumber hand roll | salmon, cucumber, nori, shari | Maki | 260 | casual | K1 |
| tekka_maki | Tuna roll | akami, nori, shari | Maki | 300 | traditional | A6 |
| akami_nigiri | Lean tuna nigiri | akami, shari | Nigiri | 380 | traditional | A6 |
| chutoro_nigiri | Medium-fatty tuna nigiri | chutoro, shari | Nigiri | 560 | premium | A6 |
| otoro_nigiri | Fatty tuna nigiri | otoro, shari | Nigiri | 880 | luxury | A6 |
| negitoro_gunkan | Tuna and scallion gunkan | tuna scraps, scallion, nori, shari | Nigiri | 320 | popular | A6 |
| moriawase | Sashimi platter (3 kinds) | 6 portions of mixed fish, shiso, daikon | Slicer | 1,100 | premium, table, counter | K1 |
| miso_soup | Miso soup | soup bowl | Soup pot | 150 | cooked, side | K2 |
| edamame | Edamame | soybean | Soup pot | 120 | veg, side, kid | Ag2 |
| seaweed_salad | Seaweed salad | wakame, sesame, vinegar | Slicer | 180 | veg, side | Ag3 |
| oshinko | Pickle plate | pickles | Slicer | 100 | veg, side, traditional | K1 |
| green_tea | Green tea | tea cup | Tea urn | 0 | free; satisfaction +5% | Ag4 |
| omakase | Omakase course (8 pieces) | Chef's choice of the best stock | Counter only | 4,800 (player-set) | luxury, counter | K5 + chef skill 4 |

\* Garnish is optional: without it the dish is 10% less satisfying.
† Supplier-only ingredient.

## 8. Customer segments
| id | Segment | When (arrival peaks) | Group | Budget per person | Patience (game min) | Likes | Seats | Style affinity |
|---|---|---|---|---|---|---|---|---|
| office | Office workers | Weekdays 11:30–13:30 (strong), 18–20 (light) | 1–2 | 1,200 | 12 | Fast, salmon, sets | Belt, counter | Modern +, Neon + |
| student | Students | 15–21, weekends | 2–4 | 700 | 20 | Cheap plates, maki, aburi, spicy | Belt | Neon ++, Kawaii ++ |
| family | Families | Weekends 12–14 and 17–20 | 3–4 | 1,000 | 20 | Cooked, kid-friendly | Tables | Seaside +, Kawaii + |
| tourist | Tourists | 11–21; ×2 in summer; buses from 3★ | 2–4 | 2,500 | 30 | Photogenic dishes, uni, ikura, aquariums | Any | Traditional ++, Seaside + |
| foodie | Connoisseurs | 18–22 | 1–2 | 5,000 | 35 | Grade A or better, seasonal, omakase | Counter | Traditional ++, Modern + |
| local | Fishermen and locals | 11–14 and 17–19 | 1–2 | 900 | 20 | Saba, madai, traditional, freshness | Counter | Seaside ++, Traditional + |
| critic | Critic | Once at each of 2.5★, 3.5★ and 4.5★ | 1 | unlimited | 40 | Judges everything; ×10 review weight | Counter | none |

Arrival base rate: 6 groups per hour for the starter shack. Scales with seats and reputation (TECH §4.5).

### Customer flow numbers (M1-10)
The `customers` section of `data/balance.json` (read into `CustomerTuning`, design M1-10 §2):

| Key | Value | Meaning |
|---|---|---|
| `arrival_strength` | light 0.4, normal 0.8, strong 1.0 | Curve of an active arrival window, by strength |
| `arrival_off_peak` | 0.2 | Curve while open with no window active |
| `max_customers` | 200 | Customers alive at once across all restaurants |
| `queue_tiles` | 8 | Tiles of the queue line, one member per tile |
| `walk_tiles_per_min` | 1.33 | Tiles a customer walks per game minute |
| `order_minutes` | 1.0 | Game minutes from sitting down to the tickets |
| `serve_wait_max_minutes` | 45 | Game minutes seated without all plates before walking out |
| `eat_minutes` | 12 | Game minutes a group eats |
| `max_stay_minutes` | 120 | Game minutes after which a group still around leaves |
| `impatient_at` | 0.3 | Share of patience (queue) or serve wait (seated) left at which a group turns impatient |
| `review_chance` | 0.5 | Chance a group that ate posts a review |
| `reviews_kept` | 100 | Reviews kept per restaurant, newest last |
| `wait_grace_minutes` | 10 | Game minutes of waiting before the wait score starts to fall |
| `variety_full_dishes` | 12 | Menu size at which the variety score is full |
| `seat_mismatch` | 0.6 | Seat score when a group is not on a preferred seat kind |
| `sold_out_penalty` | 15 | Satisfaction points per member whose first pick was sold out |
| `like_weight` | 2.0 | Order weight per matching like |
| `satisfaction_weights` | wait 0.3, quality 0.25, freshness 0.15, price 0.15, variety 0.05, seat 0.1 | Weights of the satisfaction score; they sum to 1 |

## 9. Restaurant styles
| Style | Decor kit | Price tolerance | Draws | Interior music mood |
|---|---|---|---|---|
| Traditional | Wood, *noren*, paper lanterns, tatami, bonsai, *ikebana* | +15% | Connoisseurs, tourists, locals | Koto and shamisen, calm |
| Seaside | Driftwood, nets, buoys, surfboards, string lights | +0% | Families, locals, tourists | Ukulele, acoustic |
| Modern | Light oak, concrete, pendant lights, plants | +10% | Office workers, connoisseurs | Lo-fi jazz |
| Neon Night | Neon signs, dark lacquer, generic arcade cabinet | +5% | Students, evening office workers, tourists | Synth lo-fi |
| Kawaii | Pastels, plush fish, round lamps | −5% | Students, families | Bubbly, playful |

Each style needs 12–20 decor items in total, across walls, floor, tables, lighting and signs (ART_AUDIO §11).

## 10. Research tree
Costs are in **Know-how (K)** plus coins. Prerequisites run left to right within a branch.

| Branch | Nodes, in order |
|---|---|
| **Aquaculture** | A1 Mixed stocking (mackerel, shrimp), auto-feeder, feed mill · A2 Sea pens, sea bream, yellowtail, scallop, filleting machine, harvest pump · A3 Raceways, eel, octopus (lids), squid · A4 Hatchery (own fry), sea urchin, UV sterilizer · A5 Eel breakthrough (breeding eels), broodstock genetics · A6 Ocean pens, bluefin tuna (needs 4★) |
| **Agriculture** | Ag1 Sprinklers, composting, scallion, ginger, daikon · Ag2 Sea lines (nori), salt pans, soybean, sesame · Ag3 Orchard (avocado), kelp, wakame, drip lines, planter rail · Ag4 Wasabi terraces, tea, harvester rail · Ag5 Aquaponic mastery (+50% fertility gain from nutrient water) |
| **Kitchen** | K1 Torch (aburi), slicer, mixer and oven (tamago), pickling, vinegar cellar · K2 Soy brewery, miso, roe curing, soup pot · K3 Fryer, tare, nigiri assembler · K4 Maki roller, auto slicer, recipe-switching rules · K5 Omakase mastery, fish aging (+1 grade, takes time) |
| **Hospitality** | H1 Serving robots, dishwasher (needs 1★) · H2 Decor sets for each style, display aquarium, ornamental fish · H3 Table conveyors, takeout window · H4 Kaiten loop and plate tiers (needs 2★) · H5 *Ikesu* live tanks, catering events · H6 Second restaurant license (needs 4★) |
| **Logistics** | L1 Belts, storage ramps · L2 Splitters, filters, cold storage · L3 Drone hubs, request and provide · L4 Freezer, tier-2 belts, dock and hatch throughput ×2 · L5 Drone upgrade, one dock feeding several restaurants, blueprints (copy and paste) |

Starting Know-how gain:

| Source | Know-how |
|---|---|
| First harvest of a species | 50 |
| First time a dish is served | 20 |
| Each 100 plates served | 5 |
| Each new star | 100 |
| Each critic review | 50 |

Node costs range from 30 K for tier 1 to about 600 K for tier 6.

## 11. Supplier prices (fixed, with a markup)
| Item | Price |
|---|---|
| Fry | Fry cost in §2 |
| Seeds | 5 per tile |
| Rice | 12 |
| Rice vinegar | 8 |
| Nori sheet | 10 |
| Salt | 3 |
| Soy sauce | 10 |
| Egg | 10 |
| Flour | 5 |
| Sugar | 4 |
| Mirin | 12 |
| Chili mayo | 8 |
| Feed pellet | 6 |
| Fish portions | 1.6 × the target homegrown cost (salmon 90 per portion) |
| Avocado, cucumber | 15 |
| Wasabi (tube, grade C) | 6 |

Target homegrown cost per portion: salmon ~28 with bought feed, ~18 with your own feed.
Target food-cost ratio: about 45% with supplier ingredients, 15–25% fully homegrown.

## 12. Pacing targets (checked by the balance harness)
Times are in **real play time** at 1×, assuming competent but unhurried play.

| By | The player has |
|---|---|
| 10 min | Placed a first tank and planted rice. Served a first salmon nigiri by hand, using supplier rice |
| 30 min | Hired a first staff member. A first auto-feeder is running |
| 1 h | Pipes and pumps. A second species. 1★. A kitchen belt line from the import hatch to the pass |
| 3 h | A water-treatment chain, the vinegar cellar, 10+ dishes, 2★, a first drone hub feeding the export dock |
| 8 h | A chosen restaurant style. 3★. 4+ species. Most hauling done by belts and drones. Serving robots or a kaiten loop |
| 20 h | 4★. A second restaurant. The tuna program started |
| 40 h+ | 5★. Otoro on the menu. Three restaurants |

| Unattended-play check | Target |
|---|---|
| Idle income ratio | 50–70% of the actively tuned income (R6) |
| Stability | A competent mid-game setup left alone for 7 game days: no hard stall, profit stays positive |

## 13. Starting state
- **Farm map:** an owned plot of about 64 × 64, containing:
  - the coast
  - a 6 × 6 field (unplanted)
  - a well pump
  - 1 empty round tank, connected by a short pipe to a sea intake that is stubbed but unbuilt
  - a free **supply crate** (2 × 1, 8 crates, ambient) by the farm gate beside the road, where the supplier van unloads feed (M1-12)
  - an export dock linked to the shack, and the shack's facade at the town edge (a farm structure carrying `interior_map: "shack"`)
- **The shack (interior map, 16 × 12 including walls):** the import hatch, a 4-tile belt from the hatch (deferred to M2-04, when belts exist; its tiles are kept free), a rice cooker, a nigiri station, a maki station, a pass, a wash station, a waste bin, a 4-seat counter and one table for 2, and a fridge
- **The Owner**, 20,000 c, and full supplier access.
- Notebook goals 1–3: "Stock your first tank", "Plant rice", "Serve your first plate".

## 14. Economy (added by M1-12)
Numbers live in `data/balance.json` (sections `economy` and `wages`) and `data/supplier.json`.

| Constant | Value |
|---|---|
| Co-op credit limit (baseline, fixed) | 5,000 c. Purchases are blocked at the limit; wages and running costs never are |
| Interest on debt | 2% of the coins owed, per game day, rounded up, charged at midnight |
| Refund when a building is removed | 50% of the coins actually paid for it, rounded down. Pieces that came free with the game refund 0 |
| Supplier lead time | 30 game minutes (250 ticks) |
| Largest supplier order | 200 units of one item |
| Ledger | Totals forever; the latest 200 entries; profit and loss for the latest 30 days |
| Supplier destinations | Feed pellet: the supply crate by the farm gate, then other farm storage. Every other item: the import hatch (supply crate, then other farm storage, while no hatch exists) |

Wages, per game day at skill 1. Each skill level above 1 adds 15%. The Owner draws no wage.

| Role | Wage |
|---|---|
| Fish handler | 60 |
| Farmer | 60 |
| Porter | 50 |
| Cook | 80 |
| Server | 55 |
| Dishwasher | 45 |

Running costs per hour are the per-building column in §4 and §5 (`running_cost_per_hour`). Ledger categories: `building`, `land`, `seeds`, `fry`, `supplier`, `running_costs`, `wages`, `interest`, `refund`, `debug`, and later `sales`. Buildings, land, refunds and debug are capital moves and stay out of the operating profit.
