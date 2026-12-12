# P01-2 · M1-17 · DockSystem: the crate transfer, and its tests
Branch: `task/M1-17-dock-hatch` (continue it) · Follows P01 · Size: M

## State when you start
P01 attempts 2 and 3 left four **uncommitted, reviewed, working** edits:
- `building_def.gd`
- `map_content_checks.gd`
- `data/buildings.json`
- `data/map.json`

The content loads and the existing tests pass with them.

**Your first action:** call `commit` with the message `M1-17: content for the export dock and import hatch`.

Then build **only** the system and its new tests. Updating the existing tests comes in the next packet.

**Don't read these files.** Everything you need from them is below.
- `storage_system.gd`
- `sim_world.gd`
- `world_grid.gd`
- `new_game.gd`
- `test_supplier.gd`

Read a file only if a test fails and the error names it.

## The binding design
Decisions 5–11 of `P01_M1-17_dock_hatch_sim.md` still hold. They are restated here, so don't open that file.

### The APIs you use (verified against the code)
```gdscript
# ItemBuffer (src/sim/items/item_buffer.gd)
static func create(p_role: StringName, p_map: StringName, p_cell: Vector2i, p_owner: int = EntityStore.NONE,
        p_climate: StringName = Freshness.AMBIENT, p_capacity: int = 0) -> ItemBuffer
const STORE / OUTPUT / INPUT / LOOSE: StringName
var stacks: Array[ItemStack]; var closed: bool; var map_id: StringName; var cell: Vector2i; var owner_id: int
func is_empty() -> bool
func units(item: StringName = &"") -> int
func room_for(item: StringName, crate_units: int) -> int         # units that still fit
func add(stack: ItemStack) -> void                               # owner-side, no checks
func take(item: StringName, max_qty: int, min_grade: int = 0, min_fresh: float = 0.0, ...) -> Array[ItemStack]  # least fresh first
func take_all() -> Array[ItemStack]
func to_dict() -> Dictionary                                      # saves stacks safely (stacks_to_save inside)
static func from_dict(data: Dictionary) -> ItemBuffer
# ItemStack: var item: StringName; var qty: int; func is_empty() -> bool
# Freshness.AMBIENT = &"ambient", Freshness.COLD = &"cold"
# Inventory (static): put(world, buffer, stack) -> int; take(world, buffer, item, max_qty) -> Array[ItemStack]
#   drop_loose(world, map_id, cell, stacks: Array[ItemStack], from_id) -> bool; total_units(world, item = &"") -> int
# ItemHolderSystem (extends SimSystem): override item_buffers(structure_id: int) -> Array[ItemBuffer]
#   and all_item_buffers() -> Array[ItemBuffer]. StorageSystem ages every buffer you return there.
# World: world.map_ids() -> Array[StringName]; world.map(id) -> WorldGrid; world.content.building(def_id) -> BuildingDef
#   world.content.balance().crate_units (10); world.events.push(type, entity, data); world.events.items() -> Array[SimEvent]
# WorldGrid: structures() -> Array[PlacedStructure]; structure(id) -> PlacedStructure (or null); has_structure(id) -> bool
#   kind (WorldGrid.KIND_INTERIOR = &"interior")
# PlacedStructure: id: int, def_id: StringName, origin: Vector2i, interior_map_id: StringName (= the dock's link)
# BuildingDef: kind, storage (climate), capacity, throughput_per_min: float, return_capacity: int
# ExactFloat.encode(f: float) -> String; ExactFloat.decode(v: Variant, fallback := 0.0) -> float
# DataRead.as_int / as_float / as_string_name / as_dict / as_array (value: Variant)
# NewGame.FARM = &"farm", NewGame.SHACK = &"shack"; TickOrder.LOGISTICS (StorageSystem runs before it, at LOGISTICS - 50)
```

### The registration pattern: copy it (from StorageSystem, verbatim)
```gdscript
func _sync(world: SimWorld) -> void:          # first tick after creation or load: scan every map
	if _synced:
		return
	_synced = true
	var live: Dictionary[int, bool] = {}
	for map_id: StringName in world.map_ids():
		var grid: WorldGrid = world.map(map_id)
		for s: PlacedStructure in grid.structures():
			if is_storage(world, s.def_id):           # -> your kind checks
				live[s.id] = true
				_ensure(world, map_id, s)
	for id: int in _stores.keys():
		if not live.has(id):
			_remove(world, id)

func _apply_structure_events(world: SimWorld) -> void:   # every tick: this tick's placements and removals
	for e: SimEvent in world.events.items():
		if e.type == &"structure_removed" and _stores.has(e.entity):
			_remove(world, e.entity)
		elif e.type == &"structure_placed":
			var map_id: StringName = DataRead.as_string_name(e.data.get("map"))
			var grid: WorldGrid = world.map(map_id)
			var s: PlacedStructure = grid.structure(e.entity) if grid != null else null
			if s != null and is_storage(world, s.def_id):
				_ensure(world, map_id, s)

func _remove(world: SimWorld, id: int) -> void:
	var b: ItemBuffer = _stores[id]
	_stores.erase(id)
	b.closed = true
	Inventory.drop_loose(world, b.map_id, b.cell, b.take_all(), id)   # nothing is ever lost
```
`load_state` sets `_synced = false`, so the next tick re-scans. That's how old saves with no `docks` key work.

## Files to write
1. **`src/sim/logistics/dock_state.gd`** (`class_name DockState extends RefCounted`):
   - fields `id: int`, `map_id`, `origin: Vector2i`, `link: StringName`, `inbox: ItemBuffer`, `return_bay: ItemBuffer`, `acc: float`, `return_acc: float`, `sent: int`, `returned: int`
   - `static func create(p_id, p_map, p_origin, def: BuildingDef, p_link) -> DockState`:
     - `inbox` = INPUT, `def.storage`, `def.capacity`
     - `return_bay` = OUTPUT, AMBIENT, `def.return_capacity`
   - `to_dict()` (the accumulators through `ExactFloat.encode`) and `static from_dict()`
2. **`src/sim/logistics/hatch_state.gd`** (`class_name HatchState`):
   - fields `id`, `map_id`, `origin`, `stock: ItemBuffer`, `returns: ItemBuffer`
   - `create(...)`:
     - `stock` = STORE, `def.storage`, `def.capacity`
     - `returns` = INPUT, AMBIENT, `def.return_capacity`
   - `to_dict()` and `from_dict()`
3. **`src/sim/logistics/dock_system.gd`** (`class_name DockSystem extends ItemHolderSystem`):
   - Header: `const ID: StringName = &"docks"`, `order()` → `TickOrder.LOGISTICS`, `static func of(world) -> DockSystem`.
   - Event constants: `EVENT_CRATE_SENT` = `&"crate_sent"`, `EVENT_CRATE_ARRIVED` = `&"crate_arrived"`, `EVENT_RETURN_SENT` and `EVENT_RETURN_ARRIVED`.
   - State: `var _docks: Dictionary[int, DockState]`, `var _hatches: Dictionary[int, HatchState]`, `var _synced: bool`.
   - `tick(world, dt_min)` and `fast_forward(world, dt_min)` both call `_update(world, dt_min)`. `_update` runs `_sync`, then `_apply_structure_events`, then `_transfer` for every dock in ascending id.
   - `item_buffers(id)`:
     - for a dock: `[inbox, return_bay]`
     - for a hatch: `[stock]` only. **`returns` is hidden from tile lookups**, so the supplier never fills it.
   - `all_item_buffers()`: all four buffers of every dock and hatch, sorted by structure id.
   - Queries: `docks() -> Array[DockState]` (sorted by id), `dock(id)`, `hatch_on(map_id) -> HatchState` (lowest id on that map, or null), `hatch_returns(world, map_id) -> ItemBuffer`, `sent_total() -> int`, `returned_total() -> int`.
   - **Linking:** the link is `s.interior_map_id`. If that's empty, use the first map in `world.map_ids()` that has a hatch. Resolve the target hatch on every transfer with `hatch_on(link)`. With no hatch there, skip quietly.
   - **`_transfer(world, d, h, dt_min)`**, for the dock → hatch direction (the returns go hatch → dock with `return_acc`, and push the return events):
     ```
     d.acc += def.throughput_per_min * dt_min; moved := false
     while d.acc >= 1.0:
         pick the first stack s in d.inbox.stacks with h.stock.room_for(s.item, crate_units) > 0; none -> break
         qty := mini(crate_units, h.stock.room_for(s.item, crate_units))
         for t in d.inbox.take(s.item, qty): h.stock.add(t)      # grade and freshness carry over
         d.acc -= 1.0; d.sent += 1; moved = true; push both events
     if not moved: d.acc = minf(d.acc, 1.0)                        # an idle dock never bursts
     ```
     Event data:
     - sent: `{"map", "x", "y", "to_map", "item", "qty"}`
     - arrived: `{"map", "x", "y", "from_map", "item", "qty"}`
     - Use `String(...)` for map ids, as other systems do.
   - Removing a dock or a vanished hatch: close its buffers and `Inventory.drop_loose` everything at its origin.
   - **Save.** `save_state()` → `{"docks": [...], "hatches": [...]}`. `load_state` rebuilds both dictionaries and sets `_synced = false`. In `_sync`, `_ensure` must keep a loaded state rather than replace it.
4. **`tests/sim/test_docks.gd`:** the 9 tests from the P01 packet. Their names and what they assert:
   - `test_new_game_has_a_dock_linked_to_the_shack_and_a_hatch`
   - `test_throughput_matches_data_within_one_percent`: 500 ticks with the inbox topped up and the stock emptied every tick, then 240 ± 2.4 crates sent
   - `test_full_hatch_backs_up_and_loses_nothing`
   - `test_idle_dock_does_not_bank_a_burst`
   - `test_returns_reach_the_farm_return_bay`
   - `test_transfer_keeps_grade_and_freshness`
   - `test_supplier_delivers_hatch_items_into_the_hatch_stock_never_returns`: `BuyFromSupplierCommand`. Grep its `_init` signature, but nothing else.
   - `test_removing_the_dock_drops_its_crates_as_loose`: `RemoveStructureCommand.new(NewGame.FARM, dock_id)`
   - `test_fast_forward_moves_no_more_than_live`: `world.fast_forward_step(30.0)` moves ≤ 120 crates
5. **`tests/integration/test_docks_save.gd`:**
   - `test_save_load_mid_transfer_keeps_every_crate`: `var copy: SimWorld = SimWorld.from_dict(world.to_dict())`. Grep `test_storage_save.gd` for the exact round-trip helper before you write this.
   - `test_determinism_two_runs`

Test helpers: `world = NewGame.create_world(5)` and `world.step()`. To find the dock id, take the first entry of `world.map(NewGame.FARM).structures()` with `def_id == &"export_dock"`.

## Order and checkpoints
1. Commit the content.
2. Write `dock_state.gd` and `hatch_state.gd`. Run `run_tests` with filter `test_scripts_parse` and fix any parse errors. Commit.
3. Write `dock_system.gd`, then `run_tests` with filter `test_scripts_parse`. Commit.
4. Write `test_docks.gd` and run `run_tests` with filter `test_docks` until it's green. Commit.
5. Write `test_docks_save.gd` and run it until it's green. Commit.
6. Run the full suite with `run_tests` (no filter). Don't fix failures in other tests: list them in the report, for packet P01-3.
7. Call `finish` with the report.

Use the `note` tool for facts you'll need again.
