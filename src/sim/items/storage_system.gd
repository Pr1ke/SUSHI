class_name StorageSystem
extends ItemHolderSystem
## Storage buildings, loose crates and freshness (GDD §8.5, CONTENT §6).
##
## - **Storage:** one [ItemBuffer] (role [constant ItemBuffer.STORE]) per placed
##   building of kind [code]storage[/code] on every map (the farm's shelves and
##   cold storage, a restaurant's fridge), with the definition's
##   [member BuildingDef.capacity] in crates and its [member BuildingDef.storage]
##   climate. Filters are set with [SetStorageFilterCommand]. A waste bin
##   ([constant WASTE_KIND]) gets one too: [member KitchenTuning.waste_bin_crates]
##   crates of ambient storage filtered to [member BalanceDef.spoiled_item].
## - **Loose crates:** piles on the ground, one unlimited buffer (role
##   [constant ItemBuffer.LOOSE]) per tile, for the Owner and porters until belts
##   exist. A removed storage building, plot or tank drops its items here, so
##   nothing is ever lost (R1). They don't block building.
## - **Freshness:** every tick it ages the items of every [ItemHolderSystem]'s
##   buffers ([method Freshness.decay_buffer]), so plot and tank outputs, loose
##   crates and machine buffers decay as ambient, cold storage at ×0.25. Spoiled
##   stacks turn into compost where they are.
## [codeblock]
## var st: StorageSystem = StorageSystem.of(world)
## st.storage_at(world, &"farm", cell)          # the ItemBuffer of the storage at a tile
## st.stock(world, &"shack", &"salmon_portion")  # units in the shack's storage
## st.loose_on(&"farm")                          # piles of loose crates
## [/codeblock]
## Slot: between belts and logistics ([constant TickOrder.LOGISTICS] - 50).

## System id (and save key).
const ID: StringName = &"storage"
## Building kind it tracks.
const STORAGE_KIND: StringName = &"storage"
## Building kind it also tracks: waste bins. Their buffer is an ambient STORE of
## [member KitchenTuning.waste_bin_crates] crates with the filter
## [member BalanceDef.spoiled_item] (design M1-11 §8).
const WASTE_KIND: StringName = &"waste"
## Loose crates were put down. Entity = where they came from (a removed
## structure) or none. Data: [code]map, x, y, items[/code] (plain stack dicts).
const EVENT_DROPPED: StringName = &"items_dropped"
## A storage's filters changed. Entity = the storage. Data: [code]map, items[/code].
const EVENT_FILTER_SET: StringName = &"storage_filter_set"

var _stores: Dictionary[int, ItemBuffer] = {}
## Map id -> {Vector2i: ItemBuffer}.
var _loose: Dictionary[StringName, Dictionary] = {}
## Units spoiled since the world began, by item id (any buffer of any system).
var spoiled_total: Dictionary[StringName, int] = {}
var _synced: bool = false


## The storage system of [param world], or null (bare test worlds).
static func of(world: SimWorld) -> StorageSystem:
	return world.system(ID) as StorageSystem


## See [method SimSystem.system_id].
func system_id() -> StringName:
	return ID


## See [method SimSystem.order].
func order() -> int:
	return TickOrder.LOGISTICS - 50


## Tracks storage buildings, then ages every buffer by one tick.
func tick(world: SimWorld, dt_min: float) -> void:
	_update(world, dt_min)


## The same as live ticks, in one step: decay is linear, so a 30-minute step
## ages items exactly as 250 ticks would (nothing is produced, so no efficiency
## factor applies).
func fast_forward(world: SimWorld, dt_min: float) -> void:
	_update(world, dt_min)


## See [method ItemHolderSystem.item_buffers].
func item_buffers(structure_id: int) -> Array[ItemBuffer]:
	var out: Array[ItemBuffer] = []
	if _stores.has(structure_id):
		out.append(_stores[structure_id])
	return out


## See [method ItemHolderSystem.all_item_buffers]: storages by id, then loose
## piles by map and tile.
func all_item_buffers() -> Array[ItemBuffer]:
	var out: Array[ItemBuffer] = stores()
	out.append_array(loose_on())
	return out


# --- queries --------------------------------------------------------------------------

## The storage of structure [param id], or null.
func storage(id: int) -> ItemBuffer:
	return _stores.get(id, null)


## Every storage, by ascending structure id.
func stores() -> Array[ItemBuffer]:
	var ids: Array[int] = []
	ids.assign(_stores.keys())
	ids.sort()
	var out: Array[ItemBuffer] = []
	for id: int in ids:
		out.append(_stores[id])
	return out


## The storages on [param map_id], by ascending id.
func stores_on(map_id: StringName) -> Array[ItemBuffer]:
	var out: Array[ItemBuffer] = []
	for b: ItemBuffer in stores():
		if b.map_id == map_id:
			out.append(b)
	return out


## The storage covering [param cell] of [param map_id], or null. Registers a
## storage placed earlier this tick (commands run before this system).
func storage_at(world: SimWorld, map_id: StringName, cell: Vector2i) -> ItemBuffer:
	var grid: WorldGrid = world.map(map_id)
	if grid == null or not grid.in_bounds(cell.x, cell.y):
		return null
	var s: PlacedStructure = grid.structure(grid.occupant(WorldGrid.Layer.BUILDING, cell.x, cell.y))
	if s == null or not is_storage(world, s.def_id):
		return null
	return _ensure(world, map_id, s)


## The loose pile on [param cell] of [param map_id], or null.
func loose_at(map_id: StringName, cell: Vector2i) -> ItemBuffer:
	var piles: Dictionary = _loose.get(map_id, {})
	return piles.get(cell, null)


## The loose piles on [param map_id] (every map when empty), by map, then row, then column.
func loose_on(map_id: StringName = &"") -> Array[ItemBuffer]:
	var out: Array[ItemBuffer] = []
	for m: StringName in _sorted_names(_loose.keys()):
		if not map_id.is_empty() and m != map_id:
			continue
		var piles: Dictionary = _loose[m]
		var cells: Array[Vector2i] = []
		for c: Vector2i in piles:
			cells.append(c)
		cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
		for c: Vector2i in cells:
			out.append(piles[c])
	return out


## Units of [param item] in the storage buildings of [param map_id] at effective
## grade >= [param min_grade] and freshness >= [param min_fresh].
func stock(world: SimWorld, map_id: StringName, item: StringName, min_grade: int = 0, min_fresh: float = 0.0) -> int:
	var n: int = 0
	for b: ItemBuffer in stores_on(map_id):
		n += Inventory.count(world, b, item, min_grade, min_fresh)
	return n


## Units spoiled since the world began: of [param item], or of everything when empty.
func spoiled(item: StringName = &"") -> int:
	if not item.is_empty():
		var n: int = spoiled_total.get(item, 0)
		return n
	var total: int = 0
	for key: StringName in spoiled_total:
		total += spoiled_total[key]
	return total


## True when [param def_id] is a building this system tracks: kind
## [constant STORAGE_KIND] or [constant WASTE_KIND].
static func is_storage(world: SimWorld, def_id: StringName) -> bool:
	var def: BuildingDef = world.content.building(def_id)
	return def != null and (def.kind == STORAGE_KIND or def.kind == WASTE_KIND)


# --- changes --------------------------------------------------------------------------

## Adds [param stacks] to the loose pile on [param cell] (created when needed)
## and pushes [constant EVENT_DROPPED]. Use [method Inventory.drop_loose].
func drop_loose(world: SimWorld, map_id: StringName, cell: Vector2i, stacks: Array[ItemStack],
		from_id: int = EntityStore.NONE) -> void:
	var items: Array = []
	for s: ItemStack in stacks:
		if not s.is_empty():
			items.append(s.to_dict())
	if items.is_empty():
		return
	var pile: ItemBuffer = loose_at(map_id, cell)
	if pile == null:
		pile = ItemBuffer.create(ItemBuffer.LOOSE, map_id, cell)
		if not _loose.has(map_id):
			_loose[map_id] = {}
		_loose[map_id][cell] = pile
	for s: ItemStack in stacks:
		pile.add(s)
	world.events.push(EVENT_DROPPED, from_id, {"map": String(map_id), "x": cell.x, "y": cell.y, "items": items})


## Sets the item filters of storage [param id] (empty = accept everything).
## Items already inside stay. Called by [SetStorageFilterCommand].
func set_filter(world: SimWorld, id: int, items: Array[StringName]) -> void:
	var b: ItemBuffer = storage(id)
	if b == null:
		return
	b.filters = items.duplicate()
	var names: Array = []
	for item: StringName in items:
		names.append(String(item))
	world.events.push(EVENT_FILTER_SET, id, {"map": String(b.map_id), "items": names})


# --- save -----------------------------------------------------------------------------

## See [method SimSystem.save_state].
func save_state() -> Dictionary:
	var store_list: Array = []
	for b: ItemBuffer in stores():
		store_list.append(b.to_dict())
	var loose_list: Array = []
	for b: ItemBuffer in loose_on():
		if not b.is_empty():
			loose_list.append(b.to_dict())
	var spoiled_by_item: Dictionary = {}
	for item: StringName in _sorted_names(spoiled_total.keys()):
		spoiled_by_item[String(item)] = spoiled_total[item]
	return {"stores": store_list, "loose": loose_list, "spoiled": spoiled_by_item}


## See [method SimSystem.load_state]. The grid is checked again on the next tick.
func load_state(data: Dictionary) -> void:
	_stores = {}
	_loose = {}
	spoiled_total = {}
	for entry: Variant in DataRead.as_array(data.get("stores")):
		var b: ItemBuffer = ItemBuffer.from_dict(DataRead.as_dict(entry))
		b.role = ItemBuffer.STORE
		_stores[b.owner_id] = b
	for entry: Variant in DataRead.as_array(data.get("loose")):
		var b: ItemBuffer = ItemBuffer.from_dict(DataRead.as_dict(entry))
		b.role = ItemBuffer.LOOSE
		if not _loose.has(b.map_id):
			_loose[b.map_id] = {}
		_loose[b.map_id][b.cell] = b
	var by_item: Dictionary = DataRead.as_dict(data.get("spoiled"))
	for key: Variant in by_item:
		spoiled_total[StringName(str(key))] = DataRead.as_int(by_item[key])
	_synced = false


# --- internals ------------------------------------------------------------------------

func _update(world: SimWorld, dt_min: float) -> void:
	_sync(world)
	_apply_structure_events(world)
	for b: ItemBuffer in Inventory.all_buffers(world):
		Freshness.decay_buffer(world, b, dt_min, spoiled_total)
	_prune_loose()


func _sync(world: SimWorld) -> void:
	if _synced:
		return
	_synced = true
	var live: Dictionary[int, bool] = {}
	for map_id: StringName in world.map_ids():
		var grid: WorldGrid = world.map(map_id)
		for s: PlacedStructure in grid.structures():
			if is_storage(world, s.def_id):
				live[s.id] = true
				_ensure(world, map_id, s)
	for id: int in _stores.keys():
		if not live.has(id):
			_remove(world, id)


func _apply_structure_events(world: SimWorld) -> void:
	for e: SimEvent in world.events.items():
		if e.type == &"structure_removed" and _stores.has(e.entity):
			_remove(world, e.entity)
		elif e.type == &"structure_placed":
			var map_id: StringName = DataRead.as_string_name(e.data.get("map"))
			var grid: WorldGrid = world.map(map_id)
			var s: PlacedStructure = grid.structure(e.entity) if grid != null else null
			if s != null and is_storage(world, s.def_id):
				_ensure(world, map_id, s)


func _ensure(world: SimWorld, map_id: StringName, s: PlacedStructure) -> ItemBuffer:
	if _stores.has(s.id):
		return _stores[s.id]
	var def: BuildingDef = world.content.building(s.def_id)
	var b: ItemBuffer = ItemBuffer.create(ItemBuffer.STORE, map_id, s.origin, s.id, def.storage, def.capacity)
	if def.kind == WASTE_KIND:
		b.capacity = world.content.balance().kitchen.waste_bin_crates   # crates, like every STORE
		b.climate = Freshness.AMBIENT
		b.filters = [world.content.balance().spoiled_item]
	_stores[s.id] = b
	return b


func _remove(world: SimWorld, id: int) -> void:
	var b: ItemBuffer = _stores[id]
	_stores.erase(id)
	b.closed = true
	drop_loose(world, b.map_id, b.cell, b.take_all(), id)


func _prune_loose() -> void:
	for m: StringName in _loose.keys():
		var piles: Dictionary = _loose[m]
		for c: Vector2i in piles.keys():
			var pile: ItemBuffer = piles[c]
			if pile.is_empty():
				pile.closed = true
				piles.erase(c)
		if piles.is_empty():
			_loose.erase(m)


static func _sorted_names(keys: Array) -> Array[StringName]:
	var names: Array[String] = []
	for k: Variant in keys:
		names.append(str(k))
	names.sort()
	var out: Array[StringName] = []
	for n: String in names:
		out.append(StringName(n))
	return out
