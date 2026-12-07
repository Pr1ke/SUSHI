# Game Design Document: "Reel to Roll" (working title)

Numbers in this document describe the *shape* of the design. The starting values live in `CONTENT.md`, and the balance harness tunes them.

---

## 1. Pitch
You raise fish, grow rice and run sushi restaurants on a sunny island, and you automate all of it. Outside, on one open **farm map**, you lay out tanks and pipes, rice paddies and irrigation, harvester machines, belts and carrier drones. Inside each restaurant, a separate **interior map**, you build the kitchen like a factory line: crates arrive through the import hatch, ride belts through rice cookers, slicers, ovens and mixers, and come together as dishes at the pass, where servers carry them to diners. You pick the menu, set the prices and decorate in a style. Once it's set up, it runs on its own: fish school in their tanks, drones ferry crates to the export dock, plates glide down the kitchen line, and coins tick up. You can play actively, or park the game in a corner of the screen and watch it hum.

## 2. Pillars
1. **It runs without you.** Every activity can be automated. Leaving the game alone never ruins it.
2. **Watching is a reward.** Production is visible: water flowing in pipes, crates on belts, drones in the air, plates moving down the kitchen line, servers bustling. A working setup should be pleasant to look at.
3. **Decide, don't grind.** The player's input is plans: layouts, networks, rules, menus, prices, style. It is never repetitive clicking.
4. **Two maps, one loop.** The open farm feeds the closed restaurant kitchens through the export dock (D4, D19). The restaurant's demand and money drive the farm. The resource chains close into satisfying circles (D17).
5. **Cozy, never cruel.** Problems arrive gradually and come with clear signals. There's no game over (D10).

## 3. Setting and tone
- **Shiokaze Bay** is a small, sunny fictional island town with a harbor, terraced hills, rice lowlands, a little train station and a market street.
- The player inherits a run-down seaside sushi counter and an empty fish farm. A light "Grandma's notebook" of goals gives early direction (Q5).
- The tone is warm, gently funny and unhurried. Customers' thought bubbles, readable reviews and small staff animations carry the charm.
- The food is real Japanese sushi culture, treated respectfully: real dish names with short descriptions, seasonality (*shun*), and kaiten plate-color tiers.

## 4. Active play and background play
The defining feature. The same session moves freely between two modes.

| Active play (player at the keyboard) | Background play (player watching a movie) |
|---|---|
| Build and lay out: tanks, plots, pipes, belts, machines, restaurant floor | Everything keeps producing, cooking, serving and selling |
| Design water networks and irrigation | Rules fire, staff work their shifts, deliveries run |
| Plan the menu, set prices, choose specials | Customers come and go, and reviews arrive |
| Decorate and pick a restaurant style | Alerts collect quietly. Critical ones flash the taskbar |
| Write rules, research, hire, expand land | The director camera can tour interesting events |

**Design rules for background play** (every system must follow these):
- **R1. No required input loops.** Nothing piles up waiting for a click. Outputs always flow onward or into storage. When storage is full, upstream production pauses without loss.
- **R2. Failures are gradual.** A problem goes from an early warning alert, to reduced output, to bounded losses only after long neglect (§14).
- **R3. Glanceable.** In watch mode, the player can read coins per hour, star rating, the active alert count and the time of day at a glance.
- **R4. Coming back is rewarding.** When the window regains focus after 10 real minutes or more (configurable), a **"Since you looked" report** appears: income, dishes served, notable reviews, problems solved, open issues and suggested actions. A **shift report** summarizes each in-game day.
- **R5. Running in the background is cheap.** Low CPU and GPU use when unfocused or minimized (TECH §6). Audio can duck or mute.
- **R6. Active play pays more, but idling isn't punished.** Target: a well-built setup left alone earns 50–70% of what an actively tuned one does.

**Supporting features:** watch mode (compact window, optional always-on-top, minimal HUD, director camera), speed controls (pause/1×/2×/4×), autosave when focus is lost, offline catch-up (D3) with a "While you were away" report.

## 5. Core loops
- **Moment to moment (seconds):** watch the flows, spot a status icon, inspect it, fix it.
- **Daily (one in-game day is 20 real minutes):** dawn farm work, then the restaurant opens, the lunch rush, an afternoon lull, the dinner rush, closing, and a night shift report. Fermenters, tanks and fields run on longer timers that span days.
- **Session (one to three hours):** pick a goal (a new species, a new dish, the next star, a second restaurant), plan the layout, build it, and watch it settle into a steady state.
- **Long term:** star ratings, land expansion, seasons, breeding, the bluefin tuna program, multiple restaurants in different styles.

**Example production web** (what a mid-game island looks like):
```
WATER
Sea intake ─▶ Filter ─▶ Chiller ─▶ [Salmon tanks] ─(nutrient-rich outflow)─▶ [Rice paddies] ─▶ Settling pond ─▶ (reused)
Well ─────────────────────────────▶ [Wasabi stream beds]

FARM MAP — ITEMS
[Salmon tanks] ─harvest pump─▶ Fillet machine ─▶ salmon portions ─▶ Cold storage ─▶ drones ─▶ Export dock
                                         └─▶ scraps ─┐
[Rice paddies] ─harvester cart─▶ Rice mill ─▶ rice ──┼──▶ Vinegar cellar ─▶ rice vinegar ─▶ belt ─▶ Export dock
                                       └─▶ bran ─▶ Feed mill ◀┘─▶ feed pellets ─▶ Auto-feeders ─▶ [Salmon tanks]

RESTAURANT INTERIOR MAP
Import hatch ─▶ belt ─▶ Rice cooker (rice + vinegar = sushi rice) ─┐
            └─▶ belt ─▶ salmon portions ───────────────────────────┴─▶ Nigiri station ──▶ Pass ─▶ servers ─▶ tables ─▶ coins + reviews
                                                                                           └─▶ leftovers ─▶ waste bin ─▶ (back to the farm composter)
```

## 6. The automation arc
Every job starts manual and climbs a ladder. Each rung should be a **visible** upgrade: before, someone trudges back and forth; after, a belt hums. This arc is the main source of satisfaction.

| Job | 1. Manual (Owner) | 2. Staff | 3. Machine | 4. Smart |
|---|---|---|---|---|
| Feed fish | Click the tank | Fish handler | Auto-feeder hopper filled by belt | Feed-by-appetite rule, feed mill on a belt loop |
| Harvest fish | Click the tank | Fish handler | Harvest pump onto a belt | "Harvest at market size when the export dock's salmon stock is under N" |
| Water | Change a tank's water by hand | (none) | Pumps, pipes, treatment machines | Valve rules on temperature or oxygen |
| Plant and harvest crops | Click the plot | Farmhand | Planter and harvester rail carts | Rotation and fertilizing rules |
| Processing | Owner runs the station | Processor | Automatic tier-2 machines | Recipe switching driven by demand |
| Hauling (farm) | Owner carries crates | Porter | Belts, carrier drones, export dock | Stock targets (request and provide), drone priorities |
| Kitchen line | Owner as chef at a station | Cooks run stations | Belts from the import hatch through automatic cookers, slicers, ovens, mixers and assemblers | Recipe switching and line quotas driven by demand |
| Serving | Owner serves | Servers carry plates from the pass | Serving robots, table conveyors, kaiten loop (late) | Seat routing, happy-hour rules |
| Cleaning | Owner | Cleaner | Dish-return chute and dishwasher | (none) |
| Buying and selling | Market screen | (none) | (none) | Auto-buy below a stock level, auto-sell surplus |

## 7. World and maps
The game has **two kinds of map** (D4). Every map simulates all the time in one SimWorld. The view shows one map at a time, and the player switches with a map tab bar or the `M` key (input action `map_switch`; farm ↔ last restaurant). Alerts name their map, and clicking one jumps there.

### 7.1 The farm map (open, outdoor)
- **Grid:** one tile is 1 m. Everything snaps to the grid and has four rotations.
- **Size:** 256 × 256 tiles, sold as land plots of 32 × 32. The start owns about 64 × 64 around Grandma's place, with a coast, a small field, a well and the first export dock.
- **Zones:**
  - **Coast and sea:** sea pens, seaweed lines, salt pans, sea intake.
  - **Lowlands:** paddies and fields.
  - **Hills:** a cold stream, wasabi terraces, tea rows, a cold well.
  - **Farmyard:** processing, storage, drone hubs, export docks.
  - **Town edge:** a backdrop strip with the restaurants' outside facades, the market and the train station. It's decorative; the restaurants are entered through their facade (click it to open that restaurant's map).
- **Terrain is fixed** (no terraforming). The player can dig channels and ponds, lay paths, and clear rocks and trees for a fee. Sea tiles take only sea structures.
- **Everything on the farm is open-air**: tanks, plots, machines, belts, drone hubs. Small buildings (hatchery hall, cold store) are single placeables with a roof, not enterable interiors.
- **Outside work is automated by machines and drones:** harvest pumps and harvester rail carts do the harvesting, belts move items over short distances, and carrier drones (D18) move them over long ones.

### 7.2 Restaurant maps (closed, interior)
- Each restaurant is its own **interior map**: a walled room on a tile grid, starting at about 16 × 12 and enlarged with expansion purchases (CONTENT §10). The camera is the same isometric camera, with the near walls cut low so the floor is always visible.
- The interior holds two areas the player arranges freely:
  - **Kitchen (back of house):** the **import hatch** (fixed in the back wall), belts, processing machines and assemblers, prep storage, and the **pass** (the counter where finished plates wait).
  - **Dining room (front of house):** tables, counter seats, decor, aquariums, the door where customers enter, and later serving automation.
- Customers walk in through the restaurant's front door from the street. The street outside is not simulated as a map; arrivals are a rate (§9.7).
- A second restaurant is a second interior map, linked to its own export dock on the farm (§8.5).

## 8. Farm systems

### 8.1 Water networks
- **Pieces:**
  - **Pipe**, drawn by dragging. It auto-connects and can be viewed in the Water overlay.
  - **Valve**: open, closed, or rule-driven.
  - **Pumps**, one per source:
    - **Well:** fresh, cold, limited flow per well.
    - **Sea intake:** salt water whose temperature follows the season. Plankton-rich unless filtered.
    - **Rain cistern:** M5.
  - **Inline treatment machines:**
    - **Filter:** clarity up, plankton down.
    - **Aerator:** oxygen up.
    - **Heater and chiller:** bring water to a target temperature.
    - **Salt mixer and desalinator:** set salinity.
    - **Biofilter:** nutrients down.
    - **UV sterilizer:** pathogens down.
    - **Settling pond:** nutrients down slowly. Free to run but takes a lot of space.
- **Consumers:** tanks, paddies, sprinklers and drip lines, wasabi beds, salt pans, restaurant display and *ikesu* (live) tanks.
- **Model (D7):** a network is a set of connected pipes plus the devices attached to it.
  - **Properties:** salinity (fresh, brackish or salt), temperature, oxygen, nutrients, clarity, pathogens. When several sources feed one network, their properties mix by flow-weighted average.
  - **Flow:**
    - **Supply** is the sum of the pumps' rates.
    - **Demand** is the sum of the consumers' draw.
    - **Satisfaction** = min(1, supply ÷ demand), applied to every consumer equally.
  - **Inline machines** sit between two networks. The output-side network gets the input-side properties after the machine's transform.
- **Outflow:** tanks and paddies have drain ports, and drained water forms **drain networks** that carry dirty, nutrient-rich water. A drain network can:
  - fertilize paddies and fields (aquaponics, the key closed loop)
  - pass through a biofilter or settling pond and be reused
  - empty into a sea outfall. That's free, but it lowers water quality for nearby sea structures (a gentle consequence).
- **Decisions for the player:** keep salt and fresh water separate, build temperature zones, size the pumps, and reuse water in closed loops to save running costs.

### 8.2 Aquaculture
- **Containers:**

  | Container | Size | Notes |
  |---|---|---|
  | Round tank | 3 × 3 | |
  | Raceway | 2 × 6 | For freshwater species with flowing water |
  | Dug pond | 4 × 4 and up | Cheap. Takes on air temperature and rain |
  | Sea pen | 6 × 6, on sea tiles | Uses the surrounding sea water directly. Exposed to weather |
  | Hatchery tank | | Indoor. Breeding (M5) |
  | Display aquarium, ikesu tank | | Live in the restaurant (§9.6) |
- **Stock is tracked in cohorts.** A container holds one species cohort: count, average weight, age, health, stress, and quality accumulated so far. Capacity depends on container volume and species density. (The view renders a representative school of fish, TECH §5.)
- **Needs, per species:**
  - temperature range, salinity range, minimum oxygen, maximum nutrients (waste), minimum clarity
  - feed per day, by feed type: pellets, kelp, or none. Filter feeders such as scallops need plankton, so they need *unfiltered* sea water, a fun reversal.
- **Growth:** growth per day = base rate × condition multiplier (0–1.2), where the multiplier comes from how well each need is met. Stress builds while needs are unmet. Sustained stress lowers health. Low health combined with pathogens creates a chance of sickness.
- **Losses are bounded (R2):**
  - Deaths happen only after health has stayed below 20% for more than 2 game hours.
  - At most 5% of a cohort per game hour.
  - An alert fires at the first sign of stress.
- **Lifecycle:**
  - Fry come from the supplier, or from your own hatchery once researched (M5).
  - Fry grow to juveniles, then to market size.
  - Harvest is full or partial (only fish at or above a size threshold).
  - After harvest, the tank restocks according to its rule.
- **Quality grade (C, B, A, S):** comes from average conditions over the cohort's life plus feed quality. It carries into the products and the dishes made from them.
- **Feeding visuals:** a feeding frenzy splash every time food drops in, whether the Owner, a staff member or an auto-feeder fed them. It is satisfying even when automated.
- **Species quirks give each fish personality:**
  - Octopus escape unless the tank has a lid.
  - Scallops clean the water around them.
  - Urchins eat kelp.
  - Eels can't be bred until a late research breakthrough.
  - Tuna need huge ocean pens.
  - Full list in CONTENT §2.

### 8.3 Agriculture and irrigation
- **Plot types,** painted as areas:

  | Plot | Notes |
  |---|---|
  | **Field** | Dry soil |
  | **Paddy** | Earth walls (bunds) appear automatically. Needs flooding |
  | **Orchard** | 2 × 2 trees |
  | **Stream bed** | For wasabi. Needs water flowing through it |
  | **Sea lines** | Nori, kelp and wakame, on sea tiles |
  | **Herb box** | |
- **Soil fertility** runs from 0 to 100. It drops with each harvest and is restored by compost fertilizer or nutrient-rich irrigation water.
- **Watering:**
  - **Fields:** moisture comes from sprinklers (radius) or drip lines (adjacent tiles) on a water network.
  - **Paddies:** water level comes from an inlet sluice and an outlet. Paddies need fresh water, and nutrient water gives a bonus.
  - **Wasabi:** needs a minimum flow rate at 10–15 °C.
- **Growth stages:** seed, sprout, growing, mature, then overripe (quality decays slowly). Every stage has a distinct visual. Ripe rice sways gold.
- **Automation path:**
  - The Owner or a farmhand plants and harvests.
  - Then **planter and harvester rail carts** run along a rail laid beside the plots. Very visible, very satisfying.
  - Rules handle crop rotation and fertilizing.
- Seasons affect crops in M5 (§13).

### 8.4 Processing
- **Machines turn items into items** using data-driven recipes (CONTENT §4).
- **Two tiers:**
  - A **station** needs a worker.
  - A **machine** is automatic and faster, and costs more to run.
- **Every machine has** an input buffer, an output buffer, ports for belts (D8), a recipe selector, and a floating **status icon** (§15).
- **Long-timer machines** show progress diegetically, and they're the idle player's friends:
  - fermentation cellars making vinegar, soy sauce and miso over days
  - salt pans that only work in sunshine
  - composters
- **By-products are never wasted:** scraps and bran become feed, and organic waste becomes compost.

### 8.5 Items, storage and logistics
- **Items** have a type, quantity, quality grade and freshness. Raw seafood loses freshness over time (CONTENT §6):
  - Fresh items have no penalty.
  - Aging items drop one grade.
  - Old items can't be served raw (they go to cooked dishes or feed).
  - Spoiled items go automatically to compost.
- **Storage:**

  | Storage | Effect |
  |---|---|
  | Shelves | Ambient, no effect on freshness |
  | **Cold storage** | Freshness decays at ×0.25 |
  | **Freezer** | Stops decay. Raw dishes made from frozen items drop one grade, except tuna |
  | Silo | Bulk grain |
  | Barrel rack | Liquids: vinegar, soy sauce, tare |
- **Belts (D15):**
  - **Pieces:** belt, splitter (round-robin or filtered), merger (with priority), filter gate, bridge (one belt over another), and storage in/out ramps.
  - **Throughput:** about 2 crates/s at tier 1 and 4 crates/s at tier 2 (tuned in CONTENT).
  - A blocked belt pauses everything upstream, and **items are never lost**.
- **Haulers:**
  - Porters (staff, or the Owner) handle "move X from A to B" jobs wherever there's no belt or drone coverage. They work on any map.
  - **Carrier drones (D18)**, farm map only. A **drone hub** (2 × 2) holds a few drones and has a service radius (CONTENT §5). Drones fly straight lines, carry one crate each, and take jobs from request and provide: from a provider (storage, machine output buffer, harvest pump output) to a requester (storage, machine input, export dock). More hubs and drone upgrades (speed, capacity, radius) come through research. Drones are the long-distance, low-setup option; belts are cheaper per crate and faster at volume.
  - Drones never harvest. Harvesting is done by machines (harvest pumps, harvester rail carts) or by staff.
- **Request and provide:** any storage can hold **stock targets** (requests) and a provide flag. The logistics system turns shortfalls into haul jobs, drone jobs or belt routing.
- **Getting food from the farm to a restaurant: export dock → import hatch (D19).**
  - The **export dock** (3 × 2) is placed on the farm and linked to one restaurant. Belts and drones feed it like any storage requester. It can hold stock targets driven by that restaurant's needs ("keep the kitchen supplied with 40 rice, 30 salmon portions").
  - Crates entering the dock are moved to the linked restaurant's **import hatch** at the dock's throughput (crates per game minute, CONTENT §5), chilled on the way. There are no vehicles; the dock shows crates sliding into a chute and the hatch shows them arriving.
  - The **import hatch** is fixed in the restaurant's back wall. It has one or more output ports that feed the kitchen belts, plus a small buffer. When the kitchen belts back up, the hatch fills, then the dock fills, then farm belts upstream pause (R1). Nothing is lost.
  - The link runs both ways: the hatch has a **return chute** that sends empty crates, leftovers and kitchen waste back to the dock's return bay on the farm, where they feed composters and feed mills (D17).
  - Dock throughput and buffer size are upgrades. Late-game, a dock can link to several restaurants with a split rule.

## 9. Restaurant systems

### 9.1 Building the restaurant
- Each restaurant is a closed **interior map** (§7.2). The first one, Grandma's old shack, starts as a small bare room with an import hatch, a door and a couple of tables. More restaurants are bought as licenses (CONTENT §10) and each opens as a new empty interior.
- The player paints floor and wall styles, places the door's *noren* curtain (a fabric doorway banner), and names the restaurant and its sign. The facade on the farm map's town edge updates to match.
- **Placeables:**
  - **Kitchen:** belts and belt pieces (the same pieces as the farm, §8.5), processing machines (§9.3), prep storage (fridge, rice warmer, *neta* case), the **pass**, the waste bin.
  - **Dining:** *itamae* counter (seats face a chef station), tables for 2 or 4, booths, the register.
  - **Serving automation** (later): serving robot dock, table conveyor, kaiten loop (§9.4).
  - **Atmosphere:** decor, display aquariums, *ikesu* tanks (live tanks).
- **Walls:** the room's outer walls are fixed by its size. The near walls render cut low (ART §4a) so the floor stays readable. Interior half-walls and partitions are placeable decor.

### 9.2 Service modes
The player can mix and match these in one restaurant. Each one is a different way dishes leave the pass.

| Mode | Throughput | Price and quality | Automation path | Best for |
|---|---|---|---|---|
| **Table service** | Medium | Medium–high | Servers, then serving robots, then table conveyors | Families, groups, everyone |
| **Counter (itamae)** | Low, limited by the chef station | Highest. Allows omakase | A chef at a counter station, fed by the line | Connoisseurs, locals |
| **Kaiten loop** (late upgrade) | High | Plate tiers | Fully automatic once built | Office workers, students |
| **Takeout window** | Medium | Bento boxes | Belt from the pass to the window | Everyone (M3) |

### 9.3 The kitchen line
The kitchen is a small factory. It's the restaurant's showpiece (D16).
- **Orders:** seated customers place orders (§9.7). Orders become **tickets** in the restaurant's queue. Tickets don't move items; they set **demand**, which the line uses to decide what to make next.
- **Flow:**
  1. Crates arrive at the **import hatch** (§8.5) and leave through its output ports onto belts.
  2. Belts carry them to **processing machines**. Each machine has input and output ports (D8), a buffer, and a recipe (CONTENT §4):
     - **Rice cooker:** rice + rice vinegar → sushi rice (*shari*), in batches.
     - **Slicer:** sashimi plates, platters and salads.
     - **Torch and grill:** *aburi* (seared) and grilled eel.
     - **Oven:** tamago omelet and baked dishes.
     - **Mixer:** tamago mix, later sauces and batters.
     - **Fryer:** tempura.
     - **Roller:** maki and hand rolls.
     - **Soup pot:** miso soup and broths.
  3. **Assemblers** (the nigiri and maki stations, later automatic machines) combine components into a dish (sushi rice + salmon portion → salmon nigiri). An assembler is a machine with several inputs and a plate output.
  4. Finished plates go onto the **pass**, a counter with a limited number of slots. Plates wait there for a server.
- **Stations before machines:** early on, each processing step is a **station** that needs a cook (the Owner or staff) and is slower. Automatic machines replace them through research. The line layout stays the same; only the box changes.
- **Recipe switching:** a machine or assembler can hold several recipes. By default it makes whatever dish has the most unserved tickets that it can make from its inputs. Rules can override this (§10).
- **Prep stock:** sushi rice sits in a warmer with a holding limit, and sliced *neta* in the *neta* case. Prep that ages past its limit goes to the waste bin, which empties through the return chute.
- **Dish quality** = ingredient grade × freshness × equipment tier × (cook skill, for stations).
- **Visible activity:** steam from the rice cooker, the slicer's blade, crates gliding between machines, plates popping onto the pass.

### 9.4 Serving
- **Servers** (staff, or the Owner) carry plates from the pass to the table that ordered them, then later clear the table and bring dishes back to the wash station. Server count and walking distance set table throughput, so the layout of the pass and tables matters.
- **Serving automation** comes later, through research:
  - **Serving robots:** dock by the pass, carry up to 3 plates per trip, slower to turn but never tire.
  - **Table conveyor:** a belt from the pass that ends at a table group. Plates arrive by themselves.
  - **Kaiten loop:** the player draws a closed belt loop with seats along it. The line feeds plates onto it according to a **quota policy** (min and max per dish, weighted by observed demand). Seated customers take plates that match their preferences, hunger and budget. Plates left on the loop past T (default 30 game minutes) go to the waste bin. Plate colors mark price tiers (CONTENT §7), and the stack is counted at checkout.
- **Dishwashing:** dirty dishes go to a wash station (staffed, later a dishwasher machine). Running out of clean plates slows the pass, and an alert says so.
- **Metrics:** plates per hour, average ticket time (order to table), pass waiting time, waste %.
- **Juice:** plate clatter at the pass, servers' little hurry animation at rush hour, plate stacks growing on the kaiten.

### 9.5 Menu planning
- **Dish catalog:** dishes unlock through research and available ingredients.
- **The menu:** the set of active dishes for each service mode. Each dish has a price, or a plate tier on the belt.
- **The planner shows, for every dish:**
  - ingredient cost (homegrown vs. supplier), margin, prep time, station
  - availability (days of stock)
  - demand by customer segment, tags, seasonal bonus
- **Menu size:**
  - Variety raises satisfaction up to about 12 dishes per mode.
  - Beyond that, a complexity penalty slows the kitchen.
- **Coherence bonus** when dish tags match the restaurant's style.
- **Specials board:** 1–3 daily specials, chosen by hand or by rule (for example "special = the dish we hold the most of").
- **Omakase** (counter only): the player sets the course price, and the chef composes 8 pieces from the best-quality stock. Needs a skilled itamae.

### 9.6 Style and ambience
- **Five styles:** Traditional, Seaside, Modern, Neon Night, Kawaii (CONTENT §9).
- **Decor items** carry style tags and beauty points.
  - **Style score** = the dominant style's share of all decor.
  - **Ambience** = beauty + cleanliness + comfort + noise (negative) + lighting + aquarium bonus.
- **What style changes:**
  - which customer segments come, and how many
  - price tolerance
  - the flavor of the reviews
  - **the restaurant's interior music**
- **Aquariums:**
  - **Display aquariums** hold ornamental fish bred on the farm and give a big ambience bonus. Tourists love them.
  - ***Ikesu* tanks** keep live seafood delivered from the farm. Fish taken from them count as maximum freshness for premium dishes.

### 9.7 Customers
- **Segments** (CONTENT §8): office workers, students, families, tourists, connoisseurs, locals, critics.
- **Arrival model** (per restaurant, per game hour), multiplying these factors:
  - base rate
  - time-of-day curve × weekday × season
  - reputation × style attraction × price perception × menu appeal × marketing events

  Customers arrive in groups of 1–4 through the restaurant's front door (the street outside is not simulated).
- **State machine:** arrive → queue (patience) → get seated → order (the ticket goes to the kitchen, §9.3) or pick from the kaiten → wait for the server → eat → pay → review (probabilistic) → leave. Then a server clears the table and the dishes go to washing.
- **Satisfaction components:** wait time, food quality, freshness, variety, price vs. tolerance, ambience, seat preference.
- **Readable thought bubbles** show:
  - the dish they want
  - impatience (a clock)
  - delight (hearts)
  - a sold-out item they hoped for

### 9.8 Reputation and reviews
- **Rating:** a rolling, weighted 7-day average of review scores gives a rating from 0 to 5 stars in half steps.
- **Reviews are readable.** They're templated text that names dishes and style details ("The aburi salmon was perfect, and I loved the lanterns!"). They appear in a review feed, which is fun to skim when coming back.
- **Star thresholds unlock:**
  - critic visits (each critic's review weighs 10×)
  - tourist buses
  - catering requests
  - the license for a second restaurant (CONTENT §10)

## 10. Rules and policies
The cozy equivalent of circuit networks. Rules are what let a setup run unattended *well*.
- **Rule cards** attach to a building, a zone, a restaurant, or the whole game.
  - Form: **WHEN** condition(s) (up to 3, joined by AND or OR) **→ DO** action.
  - A card can have an optional active window (time of day, days, season).
- **Conditions:**
  - item stock (at a storage or overall)
  - a tank or plot metric: size, temperature, oxygen, count, stage, fertility
  - time, day, season, weather
  - coins
  - queue length
  - how many of a dish are on the pass or the kaiten loop
  - open tickets, average ticket time
  - reputation
  - market price
- **Actions:**
  - harvest (full or partial), restock, plant crop
  - set a machine recipe, open or close a valve, set a heater or chiller target
  - set an export dock stock target, set drone hub priorities
  - buy or sell at the market, with a price limit
  - set a belt quota, set a price modifier (happy hour)
  - open or close a service mode, set specials
  - raise a custom alert
- **Defaults:** every building ships with sensible **default rules**, so the game runs well even if the player never opens the editor. Each card type also has a template picker.
- **Rule debugger:** each card shows when it last fired, or why it didn't ("salmon stock 42 is not < 30").
- **Visual:** a small rule glyph on the building that pulses when the rule fires.

## 11. Staff
- **Hiring:** a candidate board with 3 candidates that refreshes daily. Each candidate has a role aptitude, skills and a wage.
- **Roles:** farmhand, fish handler, processor, porter, mechanic (farm); cook, chef (itamae), server, dishwasher (restaurant). The Owner (D9) can do every job.
- **Maps:** each staff member is assigned to one map (the farm or a restaurant). The Owner is on one map at a time and walks between them through the restaurant door (about 2 game minutes). Clicking a job on another map sends the Owner there.
- **Skills** run from 1 to 5 per role and grow with practice. Wages scale with skill.
- **Shifts:** default shifts are generated from opening hours and farm needs. The player can edit them as schedule blocks.
- **Light needs:** a break room and a morale meter (speed ±15%). Staff only quit if morale stays at 0 for 2 days, which is rare and always warned in advance.
- **Job board:** jobs have priorities. Staff take the nearest suitable job. Jobs the player clicks go to the Owner first, at top priority.

## 12. Economy
- **Income:** dishes, takeout, catering events, and market sales of surplus seafood, crops and ornamental fish.
- **Costs:**
  - purchase price of buildings and machines
  - running costs per machine (per hour, D6)
  - wages (per day), land plots, research
  - supplier purchases
- **Supplier (always available):**
  - Sells fry, seeds and every basic ingredient at a markup. So the restaurant can **always** keep operating, and nothing stalls for good.
  - Ingredient orders arrive at a restaurant's import hatch. Fry, seeds and feed arrive at the supply crate by the farm gate.
  - Homegrown ingredients are 40–70% cheaper and can reach higher grades. The farm is the advantage, not a requirement.
- **Market:**
  - Sell prices move with supply and demand, seasons and events.
  - Selling large volumes pushes the price down.
  - A price graph shows the trend for each item.
- **Fishermen's Co-op loan:**
  - The credit line grows with the value of your assets. Interest is charged daily.
  - Coins can go negative, down to the credit limit. At the limit, purchases are blocked, but everything keeps running.
- **Ledger:** profit and loss per day by category, plus coins-per-hour graphs.

## 13. Progression
- **Two unlock currencies:**
  - **Coins.**
  - **Know-how**, earned the first time and then repeatedly for activities: harvesting a species, serving a dish, reaching quality grades, receiving reviews.
- **Research tree** (CONTENT §10) with five branches: Aquaculture, Agriculture, Kitchen, Hospitality, Logistics. There are about 8–12 nodes per branch, and some are gated by stars.
- **Land:** buy adjacent plots to open new zones.
- **Goals ("Grandma's notebook"):** an optional, ever-present list of 3 goals with small rewards. It gives direction without forcing it.
- **Late game:**
  - seasons and *shun* (M5)
  - breeding and genetics, including fat marbling for *otoro* (M5)
  - bluefin tuna ocean pens and a tuna-cutting show (M5)
  - a second and third restaurant in different styles (M5)
- **Pacing targets** are in CONTENT §12. The balance harness checks them.

## 14. Failure and safety nets
| Problem | What happens | Safety net |
|---|---|---|
| Bad water | Stress, then slower growth and lower grade, then bounded losses | Early alert. Backup aerator upgrade. Water rules |
| Feed runs out | Growth stops. Hunger stress after 1 game day | Default rule auto-buys feed with a spending cap |
| Belt jam or full storage | Upstream production pauses. No items are lost | "Output blocked" icon, with a link to where the belt is jammed |
| Kitchen line starved | The dish shows as sold out, and satisfaction dips | Default rule: supplier auto-buy to the import hatch (on, with a cap). Bottleneck hint names the missing input |
| Spoilage | Items become compost | Freshness warnings. Cold storage |
| Breakdown | The machine stops | A mechanic repairs it, or the Owner does if there's none |
| Not enough staff | Jobs queue up | The Owner fills in. Alert recommends hiring |
| Negative coins | Purchases blocked at the credit limit. Operations continue | Co-op loan |
| Weather (M5) | Storms put sea pens at risk | Storm warning a day ahead. Pen reinforcement upgrade |

Every alert has **"Go to"** and **"Suggested fix"** buttons.

## 15. Information and feedback
- **Status icons** float above every machine and container, in the spirit of Factorio's diagnostic icons but with original art:
  - working, idle, no input, output blocked
  - no water, bad water
  - no staff, broken, no recipe
- **Overlays:**
  - **Water:** type, temperature, flow, satisfaction
  - **Logistics:** belts, requests, routes, drone hub coverage, dock throughput
  - **Quality:** heatmap
  - **Fertility**
  - **Customers:** satisfaction, flow
- **Inspector panel** for any entity: stats, small history graphs, rules, upgrades, recipe.
- **Production statistics:** produced and consumed per hour for every item, over 1-hour, 1-day and 7-day windows. Bottleneck hints, for example "Rice cooker idle 40%: waiting on vinegar".
- **Alerts tray:**
  - Severities: info, warning, critical.
  - Repeats are grouped into one alert, and alerts clear themselves once the problem is resolved.
  - Critical alerts flash the taskbar (TECH §6).
- **Reports:** the shift report, the "Since you looked" report, and the "While you were away" report.
- **Juice:** coins pop and fly to the HUD on sales, a splash on harvest, items pop out of machines, and placed objects squash and stretch.

## 16. Controls (defaults, all rebindable)
| Action | Input |
|---|---|
| Pan | WASD, arrow keys, or drag with the middle mouse button |
| Zoom | Mouse wheel |
| Rotate camera | Q / E |
| Speed: pause / 1× / 2× / 4× | Space / 1 / 2 / 3 |
| Build menu | B |
| Rotate placement | R |
| Remove | X |
| Cycle overlays | Tab |
| Watch mode | F |
| Switch map (farm ↔ last restaurant) | M |
| Copy / paste area (M3) | Ctrl+C / Ctrl+V |
| Placement | Click to place. Drag to draw lines and areas (pipes, belts, plots). Shift keeps the tool |

## 17. Non-goals for version 1
Multiplayer, combat, terraforming, a power grid, direct avatar control, mobile, controller support, mod support (the data-driven design leaves the door open), real brands.
