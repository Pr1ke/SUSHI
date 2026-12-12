# M1-06 design: jobs, staff and the Owner
Binding decisions for the P02 packets. Written by the orchestrator on 2026-12-12 from GDD §6 and §11, TECH §4.4, CONTENT §1, D4 and D9, and the M1-01, M1-03, M1-05, M1-07, M1-09, M1-12 and M1-17 card notes. Once M1-06 is done, these move into the card's notes.

## 1. Shape: one system, small helper classes
- **`StaffSystem`** (`src/sim/staff/staff_system.gd`, id `&"staff"`, order `TickOrder.JOBS`) owns:
  - the `JobBoard`
  - the staff (`Dictionary[int, StaffMember]`, keyed by entity id)
  - one `PathGrid` per map

  It is the only system in the JOBS slot. TECH §3.3 names "JobSystem and StaffSystem" in one slot; a single owner avoids two systems sharing state.
- **Helpers** (plain classes, no state of their own outside what `StaffSystem` saves):
  - `JobBoard` and `Job`: data, reservations, save
  - `PathGrid`: one map's `AStarGrid2D` plus the request queue
  - `StaffMember`: one agent's state
  - `JobProducers`: static functions that find work through other systems' queries
  - `JobWork`: static functions that do a job's effect when its work finishes
  - `Movers`: moves an agent along its path
- Every file stays under 400 lines. Every class gets `##` docs.

## 2. Walkability (`PathGrid`)
- **Blocked terrain:** `sea`, `shallow`, `rock` and `wall`. **Walkable terrain:** `sand`, `land`, `road` and `floor`.
- **The building layer** blocks its tiles. The exception is structures of kind `door`, which are walkable: the front door sits on a wall tile.
- **Ground, pipe and belt layers never block.** Staff walk across plots, pipes and belts.
- **Rebuilds:** build each map's grid on the first tick. Then update only the footprint tiles named in `structure_placed` and `structure_removed` events with `set_point_solid`. That's the incremental rebuild from TECH §4.4.
- **Movement:** 8 directions, without cutting corners: `DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES`. Use the Manhattan heuristic, or the engine default; either way, deterministic.
- **Request cap:** at most `staff.path_requests_per_tick` path requests are served per tick (data: 20). The rest wait in a FIFO queue, so an agent may wait a tick for its path. A cache keyed `(map, from, to)` is cleared on any walkability change on that map.
- **The work tile for a target structure:** the walkable tiles 4-adjacent to its footprint, sorted by Manhattan distance from the agent, then by `(y, x)`. Try them in that order. The first one that gets a path wins, with at most 4 attempts.
- **Unreachable:** when no candidate gets a path, mark the job `unreachable`, release it, and push `job_unreachable` (the view shows the ALERT bubble). The producer won't re-post an unreachable `(kind, target)` for `staff.unreachable_retry_minutes` (data: 30).

## 3. Jobs (`Job`, `JobBoard`)
- **`Job` fields:**
  - `id` (an increasing int, saved)
  - `kind` (StringName), `map_id`
  - `target_id` (structure or plot entity id, or 0), `cell` (the clicked or target tile)
  - `role` (the role required: `&""` = any staff, the Owner counts as every role)
  - `priority` (int), `owner_only` (bool: a clicked job)
  - `reserved_by` (staff id, or 0), `created_tick`
  - `payload` (Dictionary: for example a haul's `item`, `qty`, `to_cell`)
- **M1 kinds** (constants on `Job`):

  | Kind | Role | Produced in M1-06? |
  |---|---|---|
  | `feed` | fish_handler | yes |
  | `harvest_tank` | fish_handler | yes |
  | `plant` | farmer | clicked only (rules come in M1-15) |
  | `harvest_plot` | farmer | yes |
  | `water` | farmer | yes |
  | `flood` | farmer | yes |
  | `haul` | porter | yes |
  | `operate` | processor | defined only; M1-08 posts it. No processor can be hired in M1 (CONTENT §14 has no wage for one), so only the Owner operates stations |
  | `cook` | cook | defined only; M1-11 posts it |
  | `serve` | server | defined only; M1-11 posts it |
  | `clear` | server | defined only; M1-11 posts it |
  | `wash` | dishwasher | defined only; M1-11 posts it |
- **Dedupe key** `(kind, map_id, target_id, payload.item)`. Posting a job whose key is already open does nothing. That way producers can re-scan freely.
- **Priorities** (data, `staff.job_priority`): clicked 100, feed 60, harvest 50, water and flood 40, haul 30.
- **Clicked jobs (D9).** A new command, **`QueueOwnerJobCommand.new(map, cell, kind)`**:
  - it validates that a matching target exists at the cell (or for `plant`, that a plot is there, plus a crop arg)
  - it posts a job with `owner_only = true` and priority 100
  - the UI (M1-13) issues this command instead of the instant commands
  - the instant commands (`FeedTankCommand` and the rest) stay as they are: scenarios and tests use them, and `JobWork` calls the same system actions they do
- **Reservation:** one job, one staff member. A staff member who leaves (shift end, map change, removed) releases its job.

## 4. Staff and assignment
- **`StaffMember` fields:**
  - `id`, `role` (`&"owner"` for the Owner), `skill` (1–5), `map_id`
  - `pos_prev` and `pos_curr: Vector2` (tile space, as M1-07's contract says)
  - `facing`, `path: PackedVector2Array`, `path_index`
  - `state` (`idle`, `walking`, `working`, `transfer`, `off_shift`)
  - `job_id`, `work_left_min`, `carry: Array[ItemStack]`
  - `shift_start` and `shift_end` (game minute of the day), `look_seed`, `name`
- **The Owner** is created by the new-game setup in `StaffSystem._sync`, on the farm at the farm gate (the supply crate's tile beside the road). The Owner has every role, earns no wage and has no shift (always on).
- **Assignment** runs every `staff.assign_interval_ticks` (data: 5):
  - idle staff on shift, in ascending id order, each take the best open unreserved job on their map
  - "best" means `owner_only` first (Owner only), then highest priority, then shortest Manhattan distance, then lowest job id
  - a staff member takes jobs whose `role` matches theirs or is empty; the Owner takes everything
  - the Owner takes non-clicked jobs only when no clicked job is open anywhere
- **Clicked jobs on another map:** the Owner walks to the restaurant door, transfers, and then does the job (§5).
- **Walking:** `staff.walk_tiles_per_min` (data: 1.33, the same pace as the M1-07 stub's 1.6 tiles/s at 1×). Each tick: `begin` (copy `pos_curr` to `pos_prev`), then move along the path by `speed × dt`.
- **Working:** when the agent arrives, `work_left_min` = `staff.work_minutes[kind]` (data, below). It counts down, and then `JobWork.finish(...)` does the effect.
- **Skill** speeds work: the time ÷ (1 + 0.1 × (skill − 1)). The factor is in data as `staff.skill_speed_step` 0.1.

## 5. Maps and the door (D4)
- **Every interior map's front door** (kind `door`) links to the farm structure that carries `interior_map` = that map, which is the restaurant facade.
- **The farm-side entry tile** comes from a new **`BuildingDef.entry`** field: a local offset `[x, y]` outside the footprint, rotated with the structure. The `shack` gets `"entry": [4, 5]`, the tile below the south edge, under the door.
  - **Check:** the facade model's door is offset to +X. P02f confirms the tile with a screenshot and may change it.
- **The interior-side tile** is the floor tile next to the door: (12, 10) in the shack.
- **Transfer:**
  1. walk to the entry tile
  2. the `transfer` state lasts `staff.map_transfer_minutes` (data: 2, CONTENT §1) and the agent is on no map; `characters_on` leaves it out
  3. the agent appears on the other side, with `map_id` changed and the revision bumped (M1-07 contract)
- Ordinary staff never change maps (GDD §11). Only the Owner does.

## 6. Job producers (`JobProducers`, every `staff.scan_interval_ticks`, data 25 = 3 game minutes)
They use only other systems' public queries:
- **`feed`:**
  - a stocked tank whose hopper `tank.feed` is below `staff.feed_refill_below` × `tank_feed_capacity` (data: 0.5)
  - and the map has the species' feed item in storage or loose crates
  - effect: take up to `feed_space` units from storage (the same lookup as `FeedTankCommand`), then `add_feed`
- **`harvest_tank`:** `LivestockSystem.total_market_ready`, per tank: a stocked tank whose cohort is market-ready. Effect: `harvest(world, id, 0)`. The output stays in `tank.output`, and a haul picks it up.
- **`harvest_plot`:** `count_tiles(...).ready > 0`. Effect: harvest the plot, using the same action as `HarvestPlotCommand`.
- **`water` and `flood`:** a field that isn't well-fed with dry tiles, or a paddy whose water level is 0 on planted tiles. Effect: the same action as the commands.
- **`haul`:**
  - sources are `OUTPUT` and `LOOSE` buffers with units (`Inventory.buffers_on`), plus tank and plot outputs (`take_output`)
  - the target is the nearest `STORE` buffer with room on the same map
  - **never the import hatch as a target** (P01, decision 5): kitchen hauls must not loop back into it
  - one job carries one crate (`crate_units`)
  - pickup is `Inventory.take_at` (or `take_output`), delivery is `Inventory.put_at`, and leftovers go to `Inventory.drop_loose` at the agent's tile
- **Plant jobs** come only from clicks in M1-06.
- Producers post at most `staff.max_posts_per_scan` (data: 50) jobs per scan, in a sorted order (by map, then target id).

## 7. Hiring, shifts and wages
- **`HireStaffCommand.new(candidate_index)`** hires from `balance.staff.hire_candidates`, a fixed list for M1; the M2-14 board replaces it. Each entry is `{name, role, skill, map}`. The list holds one of each wage role in `BalanceDef.WAGE_ROLES` (fish_handler, farmer, porter, cook, server, dishwasher), with fictional names. **Role ids follow the data:** `farmer` (CONTENT §14) is the GDD's "farmhand". `processor` comes later, with its wage.
  - A hired agent appears at its map's staff entrance: the farm gate, or the interior door tile.
  - Hiring pays nothing up front. Wages are daily.
  - Fire and dismiss commands come in M2-14.
- **Shifts.**
  - Farm staff work `staff.farm_shift` (data: `"06:00-18:00"`).
  - Restaurant staff work from 1 hour before opening to 1 hour after closing, from `RestaurantSystem`'s opening hours.
  - Off shift: the agent walks to its entrance, then its state is `off_shift` and it is hidden from `characters_on`.
- **`daily_wages(world) -> int`** is the M1-12 hook: the sum of `balance.wage_for(role, skill)` for every hired agent. The Owner is 0.

## 8. Save, determinism and fast-forward
- **Save:** the staff, the job board with its next id, the unreachable cooldowns and each agent's path. Each `PathGrid` is rebuilt from the grid on load; it isn't saved.
- **Determinism:** iterate in sorted order (staff by id, jobs by id, candidate tiles by `(y, x)`). Nothing in staff uses RNG.
- **Fast-forward** (30-minute steps), as an aggregate model:
  1. producers run once
  2. each idle agent takes up to `floor(30 / (walk estimate + work minutes))` jobs, at most `staff.ff_jobs_per_step` (data: 6)
  3. effects apply with the `ff_efficiency` factor (`livestock.ff_efficiency`, 0.85)
  4. agents end the step at their last job's work tile
- This is conservative, never more work than live (TECH §7).

## 9. New data (`balance.json`, section `staff`) and CONTENT §1 rows
```json
"walk_tiles_per_min": 1.33, "path_requests_per_tick": 20, "assign_interval_ticks": 5,
"scan_interval_ticks": 25, "max_posts_per_scan": 50, "unreachable_retry_minutes": 30,
"map_transfer_minutes": 2, "skill_speed_step": 0.1, "feed_refill_below": 0.5, "ff_jobs_per_step": 6,
"farm_shift": "06:00-18:00", "restaurant_shift_margin_minutes": 60,
"job_priority": {"clicked": 100, "feed": 60, "harvest_tank": 50, "harvest_plot": 50, "water": 40, "flood": 40, "haul": 30},
"work_minutes": {"feed": 2, "harvest_tank": 10, "plant": 0.5, "harvest_plot": 0.5, "water": 3, "flood": 3, "haul": 0.5},
"hire_candidates": [ ... six entries ... ]
```
- `plant` and `harvest_plot` are minutes per tile. `haul` is per pickup and again per drop.
- `BalanceDef` reads all of this into typed fields, following the `wages` section's pattern.

## 10. The view (P02f)
- **`StaffCharacterSource`** (`src/view/characters/staff_character_source.gd`) implements `CharacterSource` from `StaffSystem`.
- Its `revision()` bumps on hire, map change, and shift on or off.
- It maps activities to poses with the table in the M1-07 notes.
- `WorldView._show_characters` uses it.
- **Stubs:** delete the **staff** stubs. Keep the customer stub cast until M1-10, then delete `StubCharacterSource`, `StubCasts` and `--stub-ticks`.

## Packet plan
| Packet | Builds | Tests (first) |
|---|---|---|
| P02a | `balance.staff` section in `BalanceDef` and data; `PathGrid` | walkability rules; incremental update; request cap; unreachable |
| P02b | `Job` and `JobBoard`; `QueueOwnerJobCommand` | dedupe; reservation; priority order; save |
| P02c | `StaffMember`, `StaffSystem` core: the Owner, assignment, walking, work countdown, `daily_wages` | the Owner does clicked jobs first; two staff never share a job; walking speed |
| P02d | `JobProducers` and `JobWork` for the farm kinds, haul included | each kind end to end; a hired fish handler alone keeps a tank fed for 3 days |
| P02e | Map transfer, `BuildingDef.entry`, `HireStaffCommand`, shifts, fast-forward | the Owner crosses farm ↔ shack for a clicked kitchen job and back; shifts; FF ≤ live |
| P02f | `StaffCharacterSource`, the view wiring, stub cleanup, the `beans` scenario | view tests; screenshot (the orchestrator checks it) |
| P02g | The card's acceptance sweep, the CONTENT §1 rows, save and determinism for the whole system | the card's list |

## Decisions made while writing the packets (2026-12-12)
- **Role ids follow the data:** `farmer` (CONTENT §14), shown as the view's `farmhand`. M1 has no `processor` hire, because CONTENT has no wage for one, so only the Owner operates stations.
- **Work tiles** are the 4-neighbours of a footprint, so staff stand face-on (P02a's 8-ring was reverted in P02b step 0).
- **Staff entrances** come from a new optional `MapDef.staff_entrance` (default `start_focus`): farm (60, 131), the gate between the supply crate and the road; shack (12, 10).
- **Transfer.**
  - On the outdoor side, the facade's `BuildingDef.entry` (shack `[4, 5]`, farm tile (82, 155)) is the door tile.
  - On the interior side, the map's staff entrance.
  - Always filter the facade by kind `restaurant`, because the export dock also carries `interior_map_id`.
  - The Owner has a `home_map` (the farm) and returns there when idle with nothing to do where it is.
- **Feeding:** the pellets come out of storage when the feed work finishes, with no walk to the shelf in M1 (polish later).
- **Auto-harvest:** posted when `staff.auto_harvest_share` (0.5) of a cohort is at market weight, and it harvests only those fish. A clicked harvest takes them all.
- **`StaffSystem.auto_jobs`** (saved, default true) turns the producers off. Tests of other systems that a busy Owner would disturb set it false.
- **Hauling.**
  - A job carries at most one crate, in two legs.
  - Sources are OUTPUT and LOOSE buffers. Targets are STORE buffers with room, never the import hatch, picked by nearest distance, then by owner id.
  - Leftovers become a loose pile at the porter's tile.
- **Fast-forward:** the work budget is `ff_efficiency` × the step's minutes. There are no partial jobs and no map transfers during FF.
- **Stub casts** stay for the `beans`, `stress_customers` and `shack` scenarios until M1-10. All other worlds use `StaffCharacterSource`.
- **P02e is split** into P02e (map transfer) and P02e2 (hiring, shifts, fast-forward).
