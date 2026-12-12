class_name DockState
extends RefCounted
## The saved state of one export dock ([M1-17]): its two [ItemBuffer]s (the
## inbox the farm fills, the return bay the restaurant fills back), the transfer
## accumulators and the counters, so [DockSystem] can keep a save → load hash.

## Entity id of the structure (the dock's origin holder).
var id: int = 0
## The map the dock stands on.
var map_id: StringName = &""
## The dock's origin tile.
var origin: Vector2i = Vector2i.ZERO
## The linked map (the dock's `interior_map_id`, empty until linked).
var link: StringName = &""
## The dock's input buffer (role [constant ItemBuffer.INPUT]); the farm fills it.
var inbox: ItemBuffer = ItemBuffer.create(ItemBuffer.INPUT, &"", Vector2i.ZERO)
## The dock's return bay (role [constant ItemBuffer.OUTPUT]); the restaurant
## fills it with returns, [DockSystem] moves them back to the farm return bay.
var return_bay: ItemBuffer = ItemBuffer.create(ItemBuffer.OUTPUT, &"", Vector2i.ZERO)
## Crate-transfer accumulator (crates; whole crates move at >= 1.0).
var acc: float = 0.0
## Return-transfer accumulator (crates).
var return_acc: float = 0.0
## Crates sent to the linked map since creation (and across saves).
var sent: int = 0
## Returns moved back to the farm since creation (and across saves).
var returned: int = 0


## A new empty dock state for [param def] on [param p_map] at [param p_origin],
## linked to [param p_link] (`&""` until the first transfer resolves a target).
static func create(p_id: int, p_map: StringName, p_origin: Vector2i, def: BuildingDef,
		p_link: StringName) -> DockState:
	var d: DockState = DockState.new()
	d.id = p_id
	d.map_id = p_map
	d.origin = p_origin
	d.link = p_link
	d.inbox = ItemBuffer.create(ItemBuffer.INPUT, p_map, p_origin, p_id, def.storage, def.capacity)
	d.return_bay = ItemBuffer.create(ItemBuffer.OUTPUT, p_map, p_origin, p_id, Freshness.AMBIENT, def.return_capacity)
	return d


## The saved form (accumulators through [ExactFloat.encode], stacks safe).
func to_dict() -> Dictionary:
	return {"id": id, "map": String(map_id), "origin": [origin.x, origin.y], "link": String(link),
			"inbox": inbox.to_dict(), "return_bay": return_bay.to_dict(),
			"acc": ExactFloat.encode(acc), "return_acc": ExactFloat.encode(return_acc),
			"sent": sent, "returned": returned}


## Rebuilds a dock state from [method to_dict].
static func from_dict(data: Dictionary) -> DockState:
	var d: DockState = DockState.new()
	d.id = DataRead.as_int(data.get("id"))
	d.map_id = DataRead.as_string_name(data.get("map"))
	var c: Array = DataRead.as_array(data.get("origin"))
	d.origin = Vector2i(DataRead.as_int(c[0]), DataRead.as_int(c[1])) if c.size() == 2 else Vector2i.ZERO
	d.link = DataRead.as_string_name(data.get("link"))
	d.inbox = ItemBuffer.from_dict(DataRead.as_dict(data.get("inbox")))
	d.return_bay = ItemBuffer.from_dict(DataRead.as_dict(data.get("return_bay")))
	d.acc = ExactFloat.decode(data.get("acc"))
	d.return_acc = ExactFloat.decode(data.get("return_acc"))
	d.sent = DataRead.as_int(data.get("sent"))
	d.returned = DataRead.as_int(data.get("returned"))
	return d
