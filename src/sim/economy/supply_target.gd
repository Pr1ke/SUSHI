class_name SupplyTarget
extends RefCounted
## Where a supplier van unloads (GDD §12): the one function that resolves a
## delivery to item buffers.
##
## - [code]hatch[/code] (ingredients): the import hatch of a restaurant, a
##   placed building whose id is [member BalanceDef.import_hatch_def]; its buffer
##   is found with [method Inventory.holders_at] on the structure's origin.
##   **M1-17 plugs in here:** once the hatch exists in content and gets an item
##   buffer, this works without changes (any holder that accepts the item at the
##   hatch's origin is used). Until then, and whenever the hatch is full, the
##   goods fall back to the farm's storage.
## - [code]farm[/code] (feed): the supply crate by the farm gate ([member BalanceDef.supply_crate_def]),
##   then the other storage buildings of the farm map, by id, with room
##   for the item.
## With no buffer that can take the item, [method buffers] is empty and the order
## waits ([SupplierSystem]).
## [codeblock]
## SupplyTarget.buffers(world, &"hatch", &"rice")   # [hatch buffer..., farm shelves...]
## [/codeblock]


## The buffers that may take [param item] for [param destination], best first.
## Only buffers with room are returned.
static func buffers(world: SimWorld, destination: StringName, item: StringName) -> Array[ItemBuffer]:
	var out: Array[ItemBuffer] = []
	if destination == &"hatch":
		var hatch_def: StringName = world.content.balance().import_hatch_def
		for map_id: StringName in world.map_ids():
			var grid: WorldGrid = world.map(map_id)
			for s: PlacedStructure in grid.structures_of(hatch_def):
				for b: ItemBuffer in Inventory.holders_at(world, map_id, s.origin):
					if b.role != ItemBuffer.LOOSE:
						_add_if_room(world, out, b, item)
	var storage: StorageSystem = StorageSystem.of(world)
	if storage != null:
		var crate_def: StringName = world.content.balance().supply_crate_def
		var stores: Array[ItemBuffer] = storage.stores_on(NewGame.FARM)
		for pass_number: int in 2:
			for b: ItemBuffer in stores:
				var is_crate: bool = _def_of(world, b) == crate_def
				if is_crate == (pass_number == 0):
					_add_if_room(world, out, b, item)
	return out


## The place a van drives to for [param destination] and [param item]: map and
## tile of the first buffer, or an empty dictionary when nothing can take it.
static func gate(world: SimWorld, destination: StringName, item: StringName) -> Dictionary:
	var found: Array[ItemBuffer] = buffers(world, destination, item)
	if found.is_empty():
		return {}
	return {"map": found[0].map_id, "cell": found[0].cell}


static func _add_if_room(world: SimWorld, out: Array[ItemBuffer], b: ItemBuffer, item: StringName) -> void:
	if b.can_put() and b.allows(item) and Inventory.room(world, b, item) > 0 and not out.has(b):
		out.append(b)


static func _def_of(world: SimWorld, b: ItemBuffer) -> StringName:
	var grid: WorldGrid = world.map(b.map_id)
	var s: PlacedStructure = grid.structure(b.owner_id) if grid != null else null
	return s.def_id if s != null else &""
