# Technical architecture

Engine: Godot 4.x, typed GDScript (D1). This document is the contract between workstreams: if you need to deviate, raise it in `OPEN_QUESTIONS.md` first.

> Godot APIs change between minor versions. Check every engine API you use against the docs for the pinned version. The API names below are believed correct, but don't take them on trust.

## 1. Stack and project settings
- **Godot:** **4.7.2-stable** (standard build), installed with winget. `GODOT_BIN` points at `Godot_v4.7.2-stable_win64_console.exe`. The version is also pinned in `project.godot` as `project_sushi/engine/godot_version="4.7.2.stable"`. The tools warn, and a test fails, when the running engine doesn't match it.
- **Engine API reference for agents:** XML class docs generated from this exact build with `--doctool` are at `C:\Users\thepr\Documents\ProjectSushi\out\godot_api\doc\classes\<Class>.xml`. Check APIs there (grep it) instead of trusting memory. 4.7 may differ from what you remember.
- **Renderer:** Forward+ (needed for SSAO, glow and depth of field).
- **Window:** 1600 × 900 by default, resizable. Windowed, borderless and fullscreen modes, all switchable at runtime.
- **GDScript warnings:**
  - `untyped_declaration` = **error**
  - `unsafe_*` = warning
  - `return_value_discarded` = off
- **Addons:** GUT 9.7.1, the unit-test framework, in `addons/gut/`. Use the GUT 9.7 line: it is the one built for Godot 4.7. No other addons without asking.
- **External tools:**
  - **Blender 5.3** for the asset scripts, at `BLENDER_BIN` (`C:\Program Files\Blender Foundation\Blender 5.3\blender.exe`). The bpy API in 5.x differs from 3.x and 4.x tutorials. Check against the installed version, for example with `blender --background --python-expr` probes.
  - Git, with LFS for `*.glb`, `*.png`, `*.ogg` and `*.wav`.
  - Meshy only with user approval (Q3).

## 2. Architecture overview
```
 ┌───────────────────────── Godot main loop ─────────────────────────┐
 │ Input / UI ──Commands──▶ SimDriver ──step()──▶ SimWorld (pure data)│
 │                              ▲                     │               │
 │                       accumulator              events + state      │
 │                              │                     ▼               │
 │            FocusManager ─────┘            Views (Nodes, MultiMesh) │
 │                                           interpolate, juice, audio│
 └────────────────────────────────────────────────────────────────────┘
   SaveManager ⇄ SimWorld.to_dict()/from_dict()     FastForward ⇄ systems.fast_forward()
```
- **`src/core/` and `src/sim/`** are plain GDScript: `RefCounted` classes only.
  - They must not use: Nodes, the scene tree, `Time`, `OS`, `Input`, `ResourceLoader` (except the ContentDB loader), or the global RNG.
  - They must run headless and deterministically (D5).
- **`src/view/` and `src/ui/`** are Godot Nodes.
  - They read sim state and drain sim events every frame.
  - They change the sim **only** by pushing `Command` objects to `SimDriver`.
- **`SimDriver`** (an autoload Node) owns the `SimWorld`. It runs the fixed-tick accumulator, applies the speed multiplier, and drains the command queue at tick boundaries.

## 3. Simulation core
### 3.1 SimWorld
```gdscript
class_name SimWorld extends RefCounted
var world_seed: int              # world seed (saved as a decimal string; JSON loses precision above 2^53)
var tick: int                    # ticks since world creation
var clock: GameClock             # day, minute, weekday, season
var content: ContentDB           # read-only definitions from data/
var maps: Dictionary[StringName, WorldGrid]  # &"farm" plus one interior per restaurant (D4); all simulate
var entities: EntityStore        # id allocation + kind lookup
var events: EventQueue           # SimEvents emitted this tick (view drains)
var economy: Ledger              # coins, history
var stats: StatsRecorder         # production/consumption counters
var systems: Array[SimSystem]    # fixed order, see 3.3
func rng(stream: StringName) -> RandomNumberGenerator  # seeded per stream from world seed
func step() -> void              # apply queued commands, run systems once
func state_hash() -> int         # stable hash for determinism tests
```

### 3.2 SimSystem contract
```gdscript
class_name SimSystem extends RefCounted
func tick(world: SimWorld, dt_min: float) -> void            # dt_min = 0.12 game minutes
func fast_forward(world: SimWorld, dt_min: float) -> void    # coarse step (30 game minutes), aggregate model (§7)
func save_state() -> Dictionary
func load_state(data: Dictionary) -> void
```
- **State ownership:** each system owns its domain state, for example `LivestockSystem.cohorts: Dictionary[int, Cohort]`. Systems don't reach into each other's private state. They use the query methods on the other system, or events.
- **Systems that own items (M1-05):** extend `ItemHolderSystem` (itself a SimSystem) and return their `ItemBuffer`s from `item_buffers(structure_id)` and `all_item_buffers()`. `Inventory` (static) then counts, takes and puts across all of them by tile, and `StorageSystem` (slot `LOGISTICS - 50`) ages every buffer's freshness each tick. A crate is 10 units of one item (`balance.storage.crate_units`); capacities, dock and hatch buffers and belt throughput are all counted in crates.
- **Domain classes:** small `RefCounted` data classes with `to_dict()` and `from_dict()`. Prefer packed arrays for hot data (belt items, plate slots).

### 3.3 Tick order (fixed)
1. `CommandSystem`: applies the queued player commands
2. `ClockSystem`: game time; emits hour, day and season events
3. `WeatherSystem` (M5)
4. `WaterSystem`: network supply and demand, properties, consumer satisfaction
5. `LivestockSystem`: tank conditions, growth, stress, feeding, health
6. `CropSystem`: moisture, fertility, growth
7. `MachineSystem`: recipes, buffers, breakdowns
8. `BeltSystem`: item movement, transfers through ports
9. `LogisticsSystem`: requests and provides; haul jobs, drone jobs (D18), export dock → import hatch transfers (D19)
10. `JobSystem` and `StaffSystem`: job assignment, pathing, work progress, shifts
11. `RestaurantSystem`: customer arrival and states, tickets and line demand, the pass, servers and serving automation (incl. the late kaiten loop)
12. `EconomySystem`: wages, running costs, market prices, loans
13. `ReputationSystem`: reviews, star rating
14. `RulesSystem`: evaluates rule cards and queues the resulting actions as commands for the next tick
15. `AlertSystem`: raises, merges duplicates of, and resolves alerts
16. `StatsSystem`: rate counters

### 3.4 Commands
- Each command extends `SimCommand`. It has `validate(world) -> String` (an empty string means valid), `apply(world)`, and `to_dict()` / `from_dict()`.
- **Every** player action is a command: place, remove, paint plot, set rule, set price, hire, research, and so on. Rules emit commands too. Commands that act on a painted area or a placed structure the player clicked should address it **by a tile it covers** (map + cell), not by entity id: ids shift when a new starting structure is added, which would break scenarios (M1-03).
- **Command logs** are serializable, which gives us:
  - **scenarios:** a seed plus a command list (§10)
  - replay for bug reports
  - a possible undo later

### 3.5 Events
- `SimEvent { type: StringName, entity: int, data: Dictionary, tick: int }`, pushed during a tick with `world.events.push(type, entity, data)`. The queue is cleared at the start of each tick. `SimDriver` gathers the events after each tick and emits them once per frame through `ticks_advanced(ticks, events)`.
- **As built (M0-02):** systems and commands are found automatically. Any `class_name X extends SimSystem` under `src/sim/`, and any `SimCommand` under `src/`, is registered without editing a central list. Run order comes from `TickOrder` slots. See the M0-02 card notes for the API.
- The view drains events every frame to trigger juice, sounds and animations.
- AlertSystem and StatsSystem consume them too.
- Events are not saved. Anything that must persist belongs in state.

### 3.6 Clock and speed
- 10 ticks per real second at 1×, with each tick = 0.12 game minutes (CONTENT §1).
- 2× runs 20 ticks/s and 4× runs 40. Speed raises the tick count, never the tick size, which keeps runs deterministic.
- `SimDriver` runs at most 8 ticks per frame. If it falls behind, it reduces the effective speed and logs `sim_behind`. It never spirals. At 60 fps that caps debug speeds near 48× (64× needs a 144 Hz+ display); M0-02's test pins this cap, so raising it for debug speeds needs that test changed first.

### 3.7 Determinism rules
- RNG comes only from `world.rng(stream)`, and each stream is seeded from the world seed plus a hash of the stream name.
- Don't depend on iteration order that isn't guaranteed. GDScript Dictionaries keep insertion order, which is fine. Never iterate over engine-provided unordered sets.
- No wall-clock reads in the sim. The offline delta is computed outside the sim and handed to FastForward.
- Floating point is fine. We only guarantee determinism on the same build and machine.

## 4. Domain models (key algorithms)
### 4.1 Maps, grid and placement
- **Maps (D4):** `world.maps` holds one `WorldGrid` per map, keyed by a StringName id: `&"farm"` (kind `outdoor`) and one per restaurant (kind `interior`, for example `&"shack"`). Map definitions come from `data/map.json`. Every map is simulated every tick; nothing is paused because the view shows another map.
- Every placed entity stores its `map_id`. Commands that place, remove or paint carry a `map_id`. Systems iterate all maps; per-map state (belt lines, water networks, path grids) is keyed by map id.
- Maps don't share tiles. The only cross-map links are export dock → import hatch pairs (§4.3) and characters moving through a restaurant door (§4.4).
- `WorldGrid`, per map:
  - tile terrain (land, sand, sea, shallow, rock, road; interiors use `floor` and `wall`)
  - an `occupant_id` per layer: ground, building, pipe, belt
  - land plot ownership (the farm only; an interior's size grows by expansion purchases)
- **Interior surfaces (M1-09):** floor and wall styles are a content table (`data/surfaces.json`, `SurfaceDef`, one default per kind). They are painted per tile with `PaintSurfaceCommand` and stored in the restaurant's `RestaurantState`. Restaurant name, opening hours and menu also live there (`RestaurantSystem`).
- **Fixed buildings:** `BuildingDef.fixed` marks pieces the player can't move or remove (the door, the import hatch). A door is a building placed on a `wall` tile.
- **Placement** is checked against a footprint, rotation, layer, terrain rules, ownership and cost.
- **Multi-layer:** pipes and belts can sit under or over certain buildings, as each definition specifies. Two structures on different layers can share a tile only if **both** definitions list the other's layer in `stacks_with`. Structures on one layer never overlap.

### 4.2 Water networks
- When pipes or devices are placed or removed, recompute connected components with union-find. It's dirty-flagged and runs once per tick at most.
- **Per tick, per network:**
  - Supply and demand → satisfaction.
  - Mixed properties = flow-weighted average of the sources and upstream inline machines.
  - Process inline machines in topological order. If water cycles back into the same network, the loop is broken by using the previous tick's values.
- **Containers** move their internal properties toward the network's properties at a rate proportional to inflow ÷ volume. Their own waste output is added each tick.

### 4.3 Belts
- Belt tiles are grouped into **belt lines**: maximal chains with no branches.
- Each line stores its items as a packed array of `(item_ref, gap_to_next)`, the gap-based approach: an item moves only when there's room in front of it. Movement per tick is O(#lines), not O(#items).
- At a line's end, the item transfers to the next line, a splitter or merger node, or a machine or storage port, if that target accepts it. Otherwise the line backs up. **No item is ever deleted.**
- The view gets per-line item offsets and interpolates between ticks.
- **Drones (D18), farm only:** a drone is a mover with `pos_prev`/`pos_curr`, a state (idle, to_pickup, to_drop, returning) and one carried crate. Hubs take drone jobs from LogisticsSystem within their radius. Flight is a straight line at constant speed (no pathing, no collision). Reserved pickups and drops prevent double-booking, and a drone that can't drop waits hovering (the crate is never lost).
- **Export dock → import hatch (D19):** a dock holds a buffer and a `link` (restaurant map id). Each tick it moves up to `throughput × dt` crates to the linked hatch's buffer if the hatch has room; a fractional accumulator keeps the rate exact. The hatch pushes crates out of its output ports like a machine output. The return chute is the same transfer in reverse, into the dock's return bay.

### 4.4 Jobs, staff and pathing
- **JobBoard:** jobs have a kind, a target, required role or skill, a priority and a reservation.
  - Owner jobs that the player clicked get priority 100.
- **Assignment:** idle staff take jobs at most once every 5 ticks, choosing by role, then priority, then distance.
- **Pathing:** `AStarGrid2D`, a RefCounted, used inside the sim.
  - It's rebuilt incrementally when walkability changes.
  - Paths are cached.
  - At most N path requests are served per tick (default 20); the rest queue.
- **Movers** store `map_id`, `pos_prev` and `pos_curr` in tile space so the view can interpolate. View contract (M1-07): views read movers through a `CharacterSource` (`characters_on(map_id) -> Array[CharacterSnapshot]`, `revision()`), where `CharacterSnapshot` holds id, role, map_id, pos_prev, pos_curr, facing, activity, held_item, bubble, bubble_item and look_seed (`src/view/characters/`). M1-06 and M1-10 feed it from sim state.
- **Maps:** one path grid per map. Staff are assigned to a map. The Owner changes map through a restaurant door: a fixed transfer time (CONTENT §1), then reappears at the linked door tile on the other map.

### 4.5 Restaurant
- Each restaurant is an interior map plus a `Restaurant` state record (menu, prices, style, reputation, tickets) keyed by that map id.
- **Arrival generator** for each restaurant, per game minute:
  - λ = base × time-of-day curve × weekday × season × reputation × style affinity × price perception × menu appeal
  - The number of groups that arrive is drawn from a Poisson distribution with mean λ. Groups spawn at the restaurant's front door.
- **Customers** are individual FSM agents (at most about 200 in total).
- **Tickets and line demand:** an order creates a ticket (dish, table, tick). The restaurant keeps `demand[dish] = open tickets − plates on the pass for that dish`. Machines and assemblers on that map with recipe-switching on pick the highest-demand recipe they can make from their buffers (ties by dish id for determinism). Lines don't route by ticket; any matching plate can serve any ticket.
- **Pass:** a storage with N plate slots. A plate matches the oldest open ticket for its dish. Servers take serve jobs (pass → table) from the JobBoard; serving robots are movers that take the same jobs.
- **Table conveyor:** a belt line whose end node is a table group; plates on it are pre-assigned to a ticket at that table.
- **Kaiten loop (late):**
  - A ring buffer of slots with an integer head offset.
  - Each seat maps to a slot index.
  - When a plate passes a seat, run the pick check for that seat.
  - Plates enter from a belt port according to the quota policy.
  - Each plate stores the tick it was placed on, used for the freshness removal.

### 4.6 Rules
- Rule cards are data: a list of conditions, a combiner, an action and a schedule.
- They're evaluated every 10 ticks (every 1.2 game minutes). Actions are emitted as commands, and each rule has a 2-minute cooldown by default.
- Each card keeps `last_eval_result` and `last_fired_tick` for the rule debugger.

### 4.7 Stats
- Per-item produced and consumed counters, gathered per game minute into ring buffers covering the last hour, day and 7 days.
- Machines track their utilization: working, starved and blocked time.

## 5. View layer
- **One view controller per domain:** `TerrainView`, `WaterView`, `TankView`, `CropView`, `BeltView`, `MachineView`, `CharacterView`, `DroneView`, `RestaurantView`, `KaitenView` (late), `OverlayView`. Each one listens to events plus dirty flags, and never polls every entity every frame.
- **Interpolation:** `alpha = accumulator / tick_length`. Positions are lerped between `pos_prev` and `pos_curr`.
- **Rendering at scale:**
  - **Fish** are visual only. The sim stores only cohorts. Each tank renders a `MultiMeshInstance3D` school of min(count, 40) fish with boids, plus a vertex-shader swim cycle.
  - **Crops:** one MultiMesh per crop stage per chunk.
  - **Belt items and kaiten plates:** a MultiMesh per item mesh.
  - **Characters:** a Node3D each (at most about 300), with procedural animation (ART §6). If profiling demands it, move to MultiMesh with shader animation.
- **Chunking:** split the map into 32 × 32 chunks for culling and batch rebuilds.
- **Terrain (M0-10):** `ToonTiles` builds palette-coloured toon blocks per tile (grass, sand, path, stone, seabed) with a bank and underwater slope at the shore, under a `water_sea` plane. The whole world renders inside `PixelViewport` (scale 3) in `main.tscn`; UI is a sibling CanvasLayer at full resolution.
- **Maps in the view:** a `MapView` root per map; only the active map's views are in the tree and rendering. Switching map frees or hides the old views and builds the new ones from sim state (the sim never notices). Events for other maps still drive alerts and sounds-at-a-distance (a soft chime), never visuals.
- **Interior walls:** in interior maps, the two walls facing the camera (relative to its rotation) render as 0.5 m stubs, so the floor is always visible. Outdoor farm buildings are single placeables with roofs, not enterable.
- **Status icons:** billboard sprites, pooled. Hidden when zoomed out unless the status is critical.

## 6. Background runtime and focus states
`FocusManager` (an autoload) switches between these states:

| State | Trigger | Rendering | Sim | Audio |
|---|---|---|---|---|
| ACTIVE | Window focused | V-sync, uncapped up to the monitor rate | Normal | Normal |
| UNFOCUSED | Focus lost (`NOTIFICATION_APPLICATION_FOCUS_OUT`), window visible | `Engine.max_fps` = setting (default 20). Optional: SSAO, depth of field and shadow quality reduced | Normal | Setting: full, ducked −12 dB (default), or muted |
| MINIMIZED | `DisplayServer.window_get_mode() == WINDOW_MODE_MINIMIZED` | Rendering off (`RenderingServer.render_loop_enabled = false`; verify) | Normal | Same setting |
| WATCH | Player toggles watch mode | Compact window, 30 fps, minimal HUD, director camera | Normal | Normal or ducked |

- **The sim must keep exact game time in every state.** M0-07 is a spike that verifies `_process` keeps running when the window is minimized or hidden on Windows 11.
  - If it doesn't, move `SimDriver` stepping to a dedicated thread that hands the main thread a snapshot under a mutex. Document the outcome here.
- **Autosave** when focus is lost, debounced to 60 s, and every 5 real minutes.
- **Critical alerts:** `DisplayServer.window_request_attention()` (flashes the taskbar), plus an optional chime.
- **Budgets:**

  | State | Budget |
  |---|---|
  | UNFOCUSED | ≤ 5% total CPU on a modern 8-core, ≤ 10% GPU |
  | MINIMIZED | ≤ 3% CPU |

  Measured in M0-07 (§6.1) and M4-04.

### 6.1 Measured (M0-07, 2026-12-06)
**Setup.** Godot 4.7.2, Windows 11, Ryzen 5 3600 (6 cores, 12 threads), RTX 3080, 2560 × 1440 at 180 Hz. The M0 scene: stub island terrain, placeholder lights, sim at 1×. Window 1600 × 900, v-sync on.

**Method.**
- `tools/bg_probe.ps1 -Mode <mode> -Seconds 600` starts the game window with `--bg-probe=600 --bg-mode=<mode>` (`src/debug/bg_probe.gd`). The game puts itself in the state and counts sim ticks against wall time, process frames and drawn frames for 600 s. Then it brings itself back and times the return to full fps.
- Every 2 s the script samples the game process:
  - CPU: `Get-Process` CPU-time deltas.
  - GPU: the per-process "GPU Engine" 3D counters through WMI (what Task Manager shows).
  - The whole GPU: `nvidia-smi`, all apps.
- Only the samples inside the probe's `MEASURE start` … `RESULT` window count. Reports are in `out/bg_probe/`.
- The Windows session was **locked** for the whole measuring period, so no window could take focus. UNFOCUSED was therefore measured with `forced-unfocused`, which pins the UNFOCUSED policy (20 fps cap) without a real focus change.
  - The real focus-out path was still observed: on minimize the game logged `ACTIVE -> UNFOCUSED (focus_out)` and `autosave requested`.
  - A 10-minute run of `-Mode unfocused` (and `covered`) is still to do, with the screen unlocked.

| State (mode) | Game-time drift after 600 s | Process / drawn fps | CPU, % of one thread | CPU, % of all 12 threads | GPU 3D, this process (avg / max) |
|---|---|---|---|---|---|
| ACTIVE (`active`, baseline) | −0.0000 % (6000 / 6000.0 ticks) | 180 / 180 | 15.8 % | 1.32 % | 18.2 % / 45 % |
| UNFOCUSED (`forced-unfocused`) | −0.0083 % (6000 / 6000.5) | 20 / 20 | 5.8 % | 0.49 % | 10.2 % / 90 % (one spike) |
| MINIMIZED (`minimized`) | +0.0012 % (6001 / 6000.9) | 10 / 0 | 0.6 % | 0.05 % | 0.0 % / 0 % |
| UNFOCUSED (`unfocused`, real focus holder, 2026-12-07, pixel pipeline in) | −0.0222 % (5999 / 6000.3) | 20 / 20 | 1.9 % | 0.16 % | per-process counter 88.7 % / 115 % (see below); whole GPU, all apps, by nvidia-smi: 6.1 % |

No ticks were dropped in any run. The largest frame gap was 109 ms (UNFOCUSED) and 101 ms (MINIMIZED).

**Focus return.** After 10 minimized minutes the game restored its own window. Windows gave it focus back after 0.10 s, and it drew full fps (≥ 90 % of 180 in a 250 ms window) **0.26 s** after becoming ACTIVE: 173 frames in the first second. Going from the forced UNFOCUSED cap back to ACTIVE took 0.25 s. Both are within the 1 s target.

**Conclusions.**
- **`_process` keeps running while minimized on Windows 11.** The engine already skips drawing when no window can draw, and FocusManager also turns `RenderingServer.render_loop_enabled` off. The main loop runs at the MINIMIZED cap of 10 fps, and game time stays exact. **The threaded SimDriver fallback is not needed.**
- **CPU budgets are met by a wide margin** on this scene. 0.49 % of all threads UNFOCUSED, against a budget of ≤ 5 % of an 8-core; 0.05 % MINIMIZED, against ≤ 3 %. Even counted against an 8-thread machine, that is 0.73 % and 0.08 %.
- **GPU re-measured 2026-12-07 (real unfocus, pixel pipeline in):** the per-process 3D-engine counter read 88.7 % avg and 115 % max. A value over 100 % means it adds up several engine instances, so it isn't a usable budget number. nvidia-smi put the whole GPU, all apps included, at 6.1 %, which is within the ≤ 10 % budget. M4-04 should budget against whole-GPU utilization, or fix the counter query.
- **GPU is borderline when UNFOCUSED.** It averages 10.2 % on the 3D engine, against a budget of ≤ 10 %. The per-process counter reads the share of time the 3D engine is busy, which probably depends on clocks: at 20 fps the GPU likely drops to low clocks, so each frame looks "longer". Plan:
  - re-measure in M4-04 with real content
  - if it is still over, lower UNFOCUSED to 15 fps, or apply the optional SSAO / DOF / shadow reductions from the table above
- **Occlusion is invisible to Godot.** Behind the lock screen the ACTIVE baseline still drew 180 fps; Vulkan presents are not throttled when the window is hidden. A window launched while the session was locked even reported itself focused. So a locked PC, or a game left focused under another always-on-top window, keeps ACTIVE cost. Suggested plan for M4-04 (not built, see the M0-07 card):
  - an idle rule, for example ACTIVE with no input for 5 minutes → UNFOCUSED caps
  - or a small Windows session-lock check

## 7. Fast-forward and offline catch-up (D3)
- **Trigger:**
  - On load, `elapsed = now_utc − meta.saved_at_utc`. If catch-up is enabled and elapsed > 60 s, simulate min(elapsed, cap) real seconds of game time at 1×.
  - If the clock went backwards, skip catch-up.
- **Method:** step every system's `fast_forward(world, 30.0)` until the game time is covered. The aggregate models are:

  | System | Fast-forward model |
  |---|---|
  | Livestock, crops | Integrate growth using the step's average conditions |
  | Machines | Batches = min(inputs available, time ÷ duration) |
  | Belts and logistics | Instant transfers, capped by the theoretical throughput of the route; the "graph flow" approximation |
  | Restaurant | Expected customers = arrival model integral, capped by seat turnover; sales use the menu demand weights and the available stock; reviews are sampled |
  | Staff | Treated as hours of capacity per role |
  | Rules | Evaluated once per step |
- **Efficiency:** multiply outputs by `FF_EFFICIENCY = 0.85`. This keeps catch-up conservative, so active play stays better and there's nothing to exploit.
- **Performance:** 8 real hours (24 game days, 1,152 steps) must finish in ≤ 10 s, with a progress bar.
- **Validation:** a test runs the reference scenario 1 game day live and 1 game day in fast-forward. Fast-forward income must land within 75–100% of live income.
- **Report:** the "While you were away" report uses the same structure as the shift report.

## 8. Save system
- **Location:** `user://saves/<slot>/`, containing:
  - `world.json.gz`: **real gzip** (`PackedByteArray.compress(COMPRESSION_GZIP)`). In 4.7, `FileAccess.open_compressed` writes Godot's own GCPF format, not gzip. The reader accepts both.
  - `meta.json`: version, saved_at_utc, playtime, coins, stars, thumbnail path
  - `thumb.png`
- **Format:** `{ "schema": N, "seed": …, "tick": …, "systems": { name: save_state() }, "maps": { id: grid }, "entities": … }`.
- **Migrations:** `src/core/save/migrations/mNNNN.gd` holds one function per schema bump. Old saves migrate step by step.
- **Rotation:** `autosave_1..3`, plus manual slots.
- **Atomic per slot (as built in M0-04):** the whole slot is written to `<slot>.tmp/` and checked. Then `<slot>` is renamed to `.old`, `.tmp` to `<slot>`, and `.old` is deleted. An interrupted save is repaired on the next access, so the world file, `meta.json` and `thumb.png` always come from the same save.
- **Autosave triggers:** every 5 real minutes, on focus loss, and on window close. An autosave is skipped when nothing changed since the last save. Autosaves are off when headless or with `--no-autosave`.
- **API:** `SaveManager.save_slot`, `autosave(reason)`, `load_slot`, `load_latest`, `list_slots`. See the M0-04 card notes.
- **Tests:** a round trip must give `state_hash` equality, and loading a save from every older schema in `tests/fixtures/saves/` must work.
- **Floats (M1-03):** Godot's JSON parser can read some 17-digit floats back one step off, which breaks the round trip. Save floats that build up tick by tick with `ExactFloat` (`src/core/exact_float.gd`: the hex of the float's bytes; plain numbers still load). Constants and content values don't need it.

## 9. Content data and validation
- **Files:** `data/` holds one JSON file per type: `species.json`, `crops.json`, `items.json`, `machines.json`, `recipes.json`, `buildings.json`, `dishes.json`, `customers.json`, `styles.json`, `decor.json`, `research.json`, `rules_templates.json`, `supplier.json`, `balance.json` (global constants).
- **Shape:** each file is an array of objects with a unique `id`. Cross-references use ids.
- **Loading:** `ContentDB.load_all()` parses the files, validates them, and exposes typed accessors (`content.species(&"salmon")`).
- **Validation:**
  - required fields, types and numeric ranges
  - references that resolve
  - no duplicate ids
  - every item reachable by some recipe or the supplier
- **Failures:** in debug builds, an error panel appears at startup. In tests, the test fails.
- **Hot reload:** F5 in debug builds re-reads `data/` and rebuilds the definitions. Live entities keep their state but use the new numbers.
- **Text:** player-visible strings are written in English inside the data, wrapped with `tr()` at display time. Localization comes later (M6-05).

## 10. Testing and verification tools
| Tier | Where | What |
|---|---|---|
| Unit | `tests/sim/` | Per-system logic, edge cases |
| Integration | `tests/integration/` | Load a scenario, run N ticks, assert on outcomes |
| Determinism | `tests/integration/test_determinism.gd` | Two runs → equal `state_hash` |
| Save | `tests/integration/test_save.gd` | Round trip; old-save fixtures |
| Data | `tests/data/` | Every JSON file validates |
| Balance | `tools/balance.ps1` | Headless max-speed run → CSV of per-hour metrics + a markdown summary checked against CONTENT §12 |
| Visual | `tools/screenshot.ps1` | Renders a scenario to PNG. The agent opens and checks the image |
| Performance | `tools/bench.ps1` | ms per tick (average and p99), fps, entity counts, render GPU and CPU ms, written to `out/bench/`. `-NoVsync` measures uncapped; extra args pass to the game (e.g. `--no-tanks` for a baseline without tank views) |
| Lint | `tools/lint.ps1` | Raises every GDScript warning to an error in a temporary `override.cfg`, compiles every `.gd`, lists `path:line: message`, removes the override |

- **Scenarios** live in `scenarios/<name>.json`: `{ "description", "seed", "time": "HH:MM" (start time), "commands": [{ "type", "args" }], "advance_minutes": N, "camera_presets": { name: { "map", "focus": [x, z], "yaw_step", "size" } }, "default_camera" }`. Keys starting with `_` are comments. Commands use the `SimCommand.to_dict()` form, so `args` carries the map id. A run is `NewGame.create_world(seed)`, then the clock set to `time`, then every command on tick 0, then `advance_minutes` of ticks (`ScenarioRun`, M0-08).
  - They're built from an empty world by commands, so they stay valid when the save format changes.
  - A `ScenarioRecorder` debug tool exports the current session as a scenario.
- **Required scenarios:** `empty`, `style_frame`, `slice`, `mid_game`, `late_game`, `stress_belts`, `stress_customers`.
- **Screenshot runs:** `godot --path . -- --scenario=X --camera=Y --time=HH:MM --shot=out/screens/X_Y.png --quit`. This needs a real window, not `--headless`. Fixed resolution 1920 × 1080. It warms up 200 ticks first so things look alive. Use `tools/screenshot.ps1` (M0-10): it runs with `--fixed-fps 60` so repeat runs are pixel-identical, warms up with `--warmup-ticks`, checks the size with `--shot-size`, supports `--shot-sequence`/`--shot-interval`, pins FocusManager to ACTIVE during capture, and hides the tile cursor.
- **Headless runs:** tests and balance runs use `godot --headless`.
- **Dev console** (backtick key, debug builds): `coins <n>`, `time <hh:mm>`, `speed <n>` (up to 64× in debug), `ff <dur>`, `unlock all`, `spawn customer <segment>`, `scenario save <name>`. As built (M0-11): `coins` and `time` push the SimCommands `debug_set_coins` and `debug_set_time`; `ff <dur> [live]` takes durations like `1d6h30m` (a bare number is minutes) and uses the fast-forward path unless `live`. Systems add commands with `class_name X extends ConsoleCommand` (found automatically). Game args: `--debug-console`, `--debug-overlay`, `--console-exec=<line>;<line>`. F3 toggles the overlay (fps, tick ms, ticks behind, focus state, entity counts).
- **Debug overlay** (F3): fps, tick ms, ticks behind, entity counts per kind, the current focus state.

## 11. Performance budgets
| Measure | Target |
|---|---|
| Active fps | 60 fps at 1080p on a GTX 1060 / RX 580-class GPU, in the `late_game` scenario |
| Sim tick (late game, 1×) | ≤ 4 ms average, ≤ 10 ms p99 |
| Fast-forward | 8 h in ≤ 10 s |
| Load time | ≤ 5 s |
| Memory | ≤ 1.5 GB |
| `late_game` scenario size | About 2,000 placed objects, 3,000 belt items, 300 characters, 5,000 rendered fish |

## 12. Folder layout
```
project.godot  CLAUDE.md  .gitignore  .gitattributes
addons/gut/
data/                       # JSON content (§9)
src/
  core/                     # SimWorld, SimSystem, SimCommand, EventQueue, GameClock, RNG, EntityStore, save/, content/, scenario/
  sim/
    world/  water/  livestock/  crops/  production/  logistics/  staff/
    restaurant/  economy/  rules/  alerts/  stats/  fastforward/
  view/                     # domain views, camera, map switching, overlays, director camera
  ui/                       # HUD, panels, theme, watch mode
  app/                      # autoloads: SimDriver, FocusManager, SaveManager, AudioDirector, Settings
  debug/                    # console/, bench/, lint/, overlay, scenario recorder, screenshot runner, metrics/ (MetricSource registry), balance/ (BalanceRun)
assets/
  models/  textures/  shaders/  audio/{music,sfx,ambience}/  fonts/  icons/{ui,generated}/  LICENSES.md
asset_src/
  blender/                  # bpy scripts + lowpoly_kit.py
  meshy/                    # prompts + cleanup notes (only with approval)
scenarios/
tests/{sim,integration,data,fixtures}/
tools/                      # *.ps1 scripts
out/                        # git-ignored: screens, balance, bench
docs/
```

## 13. UI architecture
- **Theme:** Godot Control nodes with a single `Theme` resource (`assets/ui/theme.tres`) that follows ART §9. UI scale setting from 75% to 200%.
- **Layers:**
  - `HUD`: top bar, alerts tray, speed controls
  - `Panels`: inspector, build menu, menu planner, rules editor, staff, research, market, stats, reports
  - `Modal`: settings, save and load
  - `WatchHUD`
- **State:** panels read sim state through small presenter classes and issue commands. No panel holds authoritative state.
- **Input:** all bindings go through `InputMap` actions so they can be rebound.
