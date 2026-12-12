class_name DockSystem
extends ItemHolderSystem
## The export dock and the import hatch (M1-17, TECH §3.3): moves crates from
## the farm's export docks to the linked restaurant's import hatch at the dock's
## [method BuildingDef.throughput_per_min], and the hatch's returns back to the
## dock's return bay. Owns the two structures' [ItemBuffer]s (aged by
## StorageSystem, found by tile through [Inventory]); pushes
## [constant EVENT_CRATE_SENT], [constant EVENT_CRATE_ARRIVED],
## [constant EVENT_RETURN_SENT] and [constant EVENT_RETURN_ARRIVED].

## System id (and save key).
const ID: StringName = &"docks"
## The building def of an export dock.
const DOCK_DEF: StringName = &"export_dock"
## The building def of an import hatch.
const HATCH_DEF: StringName = &"import_hatch"
## Pushed when a crate leaves a dock for the linked map.
const EVENT_CRATE_SENT: StringName = &"crate_sent"
## Pushed when a crate reaches the linked hatch's stock.
const EVENT_CRATE_ARRIVED: StringName = &"crate_arrived"
## Pushed when a return leaves the hatch for the dock's map.
const EVENT_RETURN_SENT: StringName = &"return_sent"
## Pushed when a return reaches the dock's return bay.
const EVENT_RETURN_ARRIVED: StringName = &"return_arrived"

## The live export docks by structure id.
var _docks: Dictionary[int, DockState] = {}
## The live import hatches by structure id.
var _hatches: Dictionary[int, HatchState] = {}
## False until the next tick has scanned the maps (after creation or load).
var _synced: bool = false


## See [method SimWorld.system].
static func of(world: SimWorld) -> DockSystem:
	return world.system(ID) as DockSystem


## See [method SimSystem.system_id].
func system_id() -> StringName:
	return ID


## See [method SimSystem.order].
func order() -> int:
	return TickOrder.LOGISTICS


## Advances one tick: sync, structure events, then one transfer step per dock.
func tick(world: SimWorld, _dt_min: float) -> void:
	_update(world, GameClock.TICK_MINUTES)


## Advances one coarse fast-forward step with the same transfer math (never
## more crates than live ticks would have moved: [member DockState.acc] caps
## the burst).
func fast_forward(world: SimWorld, dt_min: float) -> void:
	_update(world, dt_min)


## See [method ItemHolderSystem.item_buffers]: the dock's inbox and return bay,
## the hatch's stock only (its returns are hidden from tile lookups, so the
## supplier never fills them).
func item_buffers(structure_id: int) -> Array[ItemBuffer]:
	var d: DockState = _docks.get(structure_id, null)
	if d != null:
		return [d.inbox, d.return_bay]
	var h: HatchState = _hatches.get(structure_id, null)
	if h != null:
		return [h.stock]
	return []


## Every buffer of every dock and hatch, sorted by structure id.
func all_item_buffers() -> Array[ItemBuffer]:
	var ids: Array[int] = _docks.keys()
	ids.append_array(_hatches.keys())
	ids.sort()
	var out: Array[ItemBuffer] = []
	for id: int in ids:
		var d: DockState = _docks.get(id, null)
		if d != null:
			out.append_array([d.inbox, d.return_bay])
			continue
		var h: HatchState = _hatches.get(id, null)
		if h != null:
			out.append_array([h.stock, h.returns])
	return out


## The live docks, sorted by structure id.
func docks() -> Array[DockState]:
	var ids: Array[int] = _docks.keys()
	ids.sort()
	var out: Array[DockState] = []
	for id: int in ids:
		out.append(_docks[id])
	return out


## The dock with structure id [param id], or null.
func dock(id: int) -> DockState:
	return _docks.get(id, null)


## The dock covering [param cell] of [param map_id], or null. Registers the
## docks and hatches of a world no tick has run in yet, and a dock placed
## earlier this tick (commands run before this system), like
## [method StorageSystem.storage_at].
func dock_at(world: SimWorld, map_id: StringName, cell: Vector2i) -> DockState:
	_sync(world)
	var grid: WorldGrid = world.map(map_id)
	if grid == null or not grid.in_bounds(cell.x, cell.y):
		return null
	var s: PlacedStructure = grid.structure(grid.occupant(WorldGrid.Layer.BUILDING, cell.x, cell.y))
	if s == null or s.def_id != DOCK_DEF:
		return null
	_ensure_dock(world, map_id, s)
	return _docks[s.id]


## The hatch with the lowest structure id on [param map_id], or null.
func hatch_on(map_id: StringName) -> HatchState:
	var best: int = -1
	for id: int in _hatches.keys():
		if _hatches[id].map_id != map_id:
			continue
		if best < 0 or id < best:
			best = id
	return _hatches[best] if best >= 0 else null


## The return buffer of the hatch on [param map_id] (the kitchen's returns), or
## null when no hatch lies there.
func hatch_returns(_world: SimWorld, map_id: StringName) -> ItemBuffer:
	var h: HatchState = hatch_on(map_id)
	return h.returns if h != null else null


## Crates sent from every dock, across saves.
func sent_total() -> int:
	var n: int = 0
	for id: int in _docks.keys():
		n += _docks[id].sent
	return n


## Returns moved back from every hatch, across saves.
func returned_total() -> int:
	var n: int = 0
	for id: int in _docks.keys():
		n += _docks[id].returned
	return n


## See [method SimSystem.save_state].
func save_state() -> Dictionary:
	var dock_list: Array = []
	for d: DockState in docks():
		dock_list.append(d.to_dict())
	var hatch_ids: Array[int] = _hatches.keys()
	hatch_ids.sort()
	var hatch_list: Array = []
	for id: int in hatch_ids:
		hatch_list.append(_hatches[id].to_dict())
	return {"docks": dock_list, "hatches": hatch_list}


## See [method SimSystem.load_state]; accepts `{}` (old saves: the next tick
## re-scans the maps).
func load_state(data: Dictionary) -> void:
	_docks = {}
	_hatches = {}
	for entry: Variant in DataRead.as_array(data.get("docks")):
		var d: DockState = DockState.from_dict(DataRead.as_dict(entry))
		_docks[d.id] = d
	for entry: Variant in DataRead.as_array(data.get("hatches")):
		var h: HatchState = HatchState.from_dict(DataRead.as_dict(entry))
		_hatches[h.id] = h
	_synced = false


# --- internals -------------------------------------------------------------------------


func _update(world: SimWorld, dt_min: float) -> void:
	_sync(world)
	_apply_structure_events(world)
	for d: DockState in docks():
		_step_dock(world, d, dt_min)


## First tick after creation or load: scan every map for docks and hatches, keep
## loaded states, drop vanished structures.
func _sync(world: SimWorld) -> void:
	if _synced:
		return
	_synced = true
	var live_docks: Dictionary[int, bool] = {}
	var live_hatches: Dictionary[int, bool] = {}
	for map_id: StringName in world.map_ids():
		var grid: WorldGrid = world.map(map_id)
		for s: PlacedStructure in grid.structures():
			if s.def_id == DOCK_DEF:
				live_docks[s.id] = true
				_ensure_dock(world, map_id, s)
			elif s.def_id == HATCH_DEF:
				live_hatches[s.id] = true
				_ensure_hatch(world, map_id, s)
	for id: int in _docks.keys():
		if not live_docks.has(id):
			_remove_dock(world, id)
	for id: int in _hatches.keys():
		if not live_hatches.has(id):
			_remove_hatch(world, id)


## This tick's placements and removals.
func _apply_structure_events(world: SimWorld) -> void:
	for e: SimEvent in world.events.items():
		if e.type == &"structure_removed":
			if _docks.has(e.entity):
				_remove_dock(world, e.entity)
			elif _hatches.has(e.entity):
				_remove_hatch(world, e.entity)
		elif e.type == &"structure_placed":
			var map_id: StringName = DataRead.as_string_name(e.data.get("map"))
			var grid: WorldGrid = world.map(map_id)
			var s: PlacedStructure = grid.structure(e.entity) if grid != null else null
			if s == null:
				continue
			if s.def_id == DOCK_DEF:
				_ensure_dock(world, map_id, s)
			elif s.def_id == HATCH_DEF:
				_ensure_hatch(world, map_id, s)


## Keeps a loaded dock state or creates one; refreshes map and link.
func _ensure_dock(world: SimWorld, map_id: StringName, s: PlacedStructure) -> void:
	var d: DockState = _docks.get(s.id, null)
	if d == null:
		var def: BuildingDef = world.content.building(DOCK_DEF)
		_docks[s.id] = DockState.create(s.id, map_id, s.origin, def, s.interior_map_id)
	else:
		d.map_id = map_id
		d.origin = s.origin


## Keeps a loaded hatch state or creates one.
func _ensure_hatch(world: SimWorld, map_id: StringName, s: PlacedStructure) -> void:
	if _hatches.has(s.id):
		return
	var def: BuildingDef = world.content.building(HATCH_DEF)
	_hatches[s.id] = HatchState.create(s.id, map_id, s.origin, def)


## One transfer step of [param d] (dock → hatch and hatch → dock).
func _step_dock(world: SimWorld, d: DockState, dt_min: float) -> void:
	var grid: WorldGrid = world.map(d.map_id)
	var s: PlacedStructure = grid.structure(d.id) if grid != null else null
	if s == null:
		return
	var def: BuildingDef = world.content.building(s.def_id)
	if d.link != s.interior_map_id:
		d.link = s.interior_map_id
	if d.link.is_empty():
		d.link = _first_hatch_map(world)
	if d.link.is_empty():
		return
	var h: HatchState = hatch_on(d.link)
	if h == null:
		return
	var crate_units: int = world.content.balance().crate_units
	# dock -> hatch
	d.acc += def.throughput_per_min * dt_min
	var moved: bool = false
	while d.acc >= 1.0:
		var pick: ItemStack = _pick_sendable(d, h, crate_units)
		if pick == null:
			break
		var room: int = h.stock.room_for(pick.item, crate_units)
		var qty: int = mini(crate_units, room)
		var moved_qty: int = 0
		for t: ItemStack in d.inbox.take(pick.item, qty):
			h.stock.add(t)
			moved_qty += t.qty
		qty = moved_qty   # the events report what actually moved
		d.acc -= 1.0
		d.sent += 1
		moved = true
		world.events.push(EVENT_CRATE_SENT, d.id, {"map": String(d.map_id), "x": d.origin.x, "y": d.origin.y,
				"to_map": String(d.link), "item": String(pick.item), "qty": qty})
		world.events.push(EVENT_CRATE_ARRIVED, h.id, {"map": String(h.map_id), "x": h.origin.x, "y": h.origin.y,
				"from_map": String(d.map_id), "item": String(pick.item), "qty": qty})
	if not moved:
		d.acc = minf(d.acc, 1.0)
	# hatch -> dock (returns)
	d.return_acc += def.throughput_per_min * dt_min
	var returned: bool = false
	while d.return_acc >= 1.0:
		var pick: ItemStack = _pick_returnable(d, h, crate_units)
		if pick == null:
			break
		var room: int = d.return_bay.room_for(pick.item, crate_units)
		var qty: int = mini(crate_units, room)
		var moved_qty: int = 0
		for t: ItemStack in h.returns.take(pick.item, qty):
			d.return_bay.add(t)
			moved_qty += t.qty
		qty = moved_qty   # the events report what actually moved
		d.return_acc -= 1.0
		d.returned += 1
		returned = true
		world.events.push(EVENT_RETURN_SENT, h.id, {"map": String(h.map_id), "x": h.origin.x, "y": h.origin.y,
				"to_map": String(d.map_id), "item": String(pick.item), "qty": qty})
		world.events.push(EVENT_RETURN_ARRIVED, d.id, {"map": String(d.map_id), "x": d.origin.x, "y": d.origin.y,
				"from_map": String(h.map_id), "item": String(pick.item), "qty": qty})
	if not returned:
		d.return_acc = minf(d.return_acc, 1.0)


## The first inbox stack the hatch's stock has room for, or null.
func _pick_sendable(d: DockState, h: HatchState, crate_units: int) -> ItemStack:
	for s: ItemStack in d.inbox.stacks:
		if h.stock.room_for(s.item, crate_units) > 0:
			return s
	return null


## The first hatch-return stack the dock's return bay has room for, or null.
func _pick_returnable(d: DockState, h: HatchState, crate_units: int) -> ItemStack:
	for s: ItemStack in h.returns.stacks:
		if d.return_bay.room_for(s.item, crate_units) > 0:
			return s
	return null


## The first map in [method SimWorld.map_ids] that has a hatch, or `&""`.
func _first_hatch_map(world: SimWorld) -> StringName:
	for map_id: StringName in world.map_ids():
		if hatch_on(map_id) != null:
			return map_id
	return &""


## Closes a dock's buffers and drops its items as loose crates
## (nothing is ever lost, GDD §14).
func _remove_dock(world: SimWorld, id: int) -> void:
	var d: DockState = _docks[id]
	_docks.erase(id)
	d.inbox.closed = true
	d.return_bay.closed = true
	var all: Array[ItemStack] = d.inbox.take_all()
	all.append_array(d.return_bay.take_all())
	Inventory.drop_loose(world, d.map_id, d.origin, all, id)


## Closes a hatch's buffers and drops its items as loose crates
## (nothing is ever lost, GDD §14).
func _remove_hatch(world: SimWorld, id: int) -> void:
	var h: HatchState = _hatches[id]
	_hatches.erase(id)
	h.stock.closed = true
	h.returns.closed = true
	var all: Array[ItemStack] = h.stock.take_all()
	all.append_array(h.returns.take_all())
	Inventory.drop_loose(world, h.map_id, h.origin, all, id)
