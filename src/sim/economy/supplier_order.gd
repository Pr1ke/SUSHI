class_name SupplierOrder
extends RefCounted
## One supplier order on its way (GDD §12): paid for at once, delivered by a van
## after the lead time. Saved with [SupplierSystem].

## The van is on the road.
const IN_TRANSIT: StringName = &"in_transit"
## The van has arrived but some goods couldn't be unloaded yet (no room). They stay
## on the van, nothing is lost, and unloading is retried every tick.
const WAITING: StringName = &"waiting"

## Entity id (kind [code]supplier_order[/code]).
var id: int = EntityStore.NONE
## Item ordered.
var item: StringName = &""
## Units ordered.
var qty: int = 0
## Units not unloaded yet.
var remaining: int = 0
## Coins paid.
var paid: int = 0
## Where it goes: [constant SupplierDef.DESTINATIONS].
var destination: StringName = &"hatch"
## Clock tick of the order.
var ordered_tick: int = 0
## Clock tick the van arrives.
var arrive_tick: int = 0
## [constant IN_TRANSIT] or [constant WAITING].
var state: StringName = IN_TRANSIT
## Clock tick of the first failed unloading, or -1.
var blocked_since: int = -1


## The order as JSON-safe data.
func to_dict() -> Dictionary:
	return {"id": id, "item": String(item), "qty": qty, "remaining": remaining, "paid": paid,
			"dest": String(destination), "ordered": ordered_tick, "arrive": arrive_tick,
			"state": String(state), "blocked_since": blocked_since}


## Restores an order from [method to_dict].
static func from_dict(data: Dictionary) -> SupplierOrder:
	var o: SupplierOrder = SupplierOrder.new()
	o.id = DataRead.as_int(data.get("id"), EntityStore.NONE)
	o.item = DataRead.as_string_name(data.get("item"))
	o.qty = DataRead.as_int(data.get("qty"))
	o.remaining = DataRead.as_int(data.get("remaining"))
	o.paid = DataRead.as_int(data.get("paid"))
	o.destination = DataRead.as_string_name(data.get("dest"), &"hatch")
	o.ordered_tick = DataRead.as_int(data.get("ordered"))
	o.arrive_tick = DataRead.as_int(data.get("arrive"))
	o.state = DataRead.as_string_name(data.get("state"), IN_TRANSIT)
	o.blocked_since = DataRead.as_int(data.get("blocked_since"), -1)
	return o
