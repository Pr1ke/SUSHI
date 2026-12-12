class_name HatchState
extends RefCounted
## The saved state of one import hatch ([M1-17]): its stock buffer (the kitchen's
## supply, role [constant ItemBuffer.STORE]) and its return buffer (role
## [constant ItemBuffer.INPUT], hidden from tile lookups so the supplier never
## fills it).

## Entity id of the structure (the hatch's origin holder).
var id: int = 0
## The map the hatch stands on (a restaurant interior).
var map_id: StringName = &""
## The hatch's origin tile.
var origin: Vector2i = Vector2i.ZERO
## The stock buffer (role [constant ItemBuffer.STORE]); [DockSystem] adds crates
## sent from the farm's export dock, the kitchen takes from it.
var stock: ItemBuffer = ItemBuffer.create(ItemBuffer.STORE, &"", Vector2i.ZERO)
## The return buffer (role [constant ItemBuffer.INPUT]); the kitchen puts returns
## here, [DockSystem] moves them back to the farm.
var returns: ItemBuffer = ItemBuffer.create(ItemBuffer.INPUT, &"", Vector2i.ZERO)


## A new empty hatch state for [param def] on [param p_map] at [param p_origin].
static func create(p_id: int, p_map: StringName, p_origin: Vector2i, def: BuildingDef) -> HatchState:
	var h: HatchState = HatchState.new()
	h.id = p_id
	h.map_id = p_map
	h.origin = p_origin
	h.stock = ItemBuffer.create(ItemBuffer.STORE, p_map, p_origin, p_id, def.storage, def.capacity)
	h.returns = ItemBuffer.create(ItemBuffer.INPUT, p_map, p_origin, p_id, Freshness.AMBIENT, def.return_capacity)
	return h


## The saved form (stacks saved safely through [method ItemBuffer.to_dict]).
func to_dict() -> Dictionary:
	return {"id": id, "map": String(map_id), "origin": [origin.x, origin.y],
			"stock": stock.to_dict(), "returns": returns.to_dict()}


## Rebuilds a hatch state from [method to_dict].
static func from_dict(data: Dictionary) -> HatchState:
	var h: HatchState = HatchState.new()
	h.id = DataRead.as_int(data.get("id"))
	h.map_id = DataRead.as_string_name(data.get("map"))
	var c: Array = DataRead.as_array(data.get("origin"))
	h.origin = Vector2i(DataRead.as_int(c[0]), DataRead.as_int(c[1])) if c.size() == 2 else Vector2i.ZERO
	h.stock = ItemBuffer.from_dict(DataRead.as_dict(data.get("stock")))
	h.returns = ItemBuffer.from_dict(DataRead.as_dict(data.get("returns")))
	return h
