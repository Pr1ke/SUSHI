class_name SupplierSystem
extends SimSystem
## The supplier (GDD §12, CONTENT §11): always available, fixed prices, a van that
## delivers after [member BalanceDef.supplier_lead_minutes] game minutes.
## [codeblock]
## SimDriver.push_command(BuyFromSupplierCommand.new(&"rice", 40))
## SupplierSystem.of(world).orders()          # the vans on the road
## [/codeblock]
## An order is paid when placed ([BuyFromSupplierCommand]). Its goods arrive at
## the buffers [SupplyTarget] picks. If they don't fit (no hatch, no farm storage
## with room) the van waits at the gate: the order stays pending, nothing is lost
## or refunded, and [constant EVENT_BLOCKED] repeats every game hour (an alert for
## the M2 alert system) until the player makes room. Unloading is retried every tick.
##
## **Events** (all through [code]world.events[/code]; the entity is the order id).
## Data always holds [code]item, qty, dest[/code] plus:
## - [constant EVENT_DISPATCHED]: the van leaves; [code]arrive_tick, lead_ticks[/code].
## - [constant EVENT_ARRIVED]: the van reaches the gate at its arrival tick.
## - [constant EVENT_DELIVERED]: goods went into a buffer; [code]units, map, x, y, done[/code].
## - [constant EVENT_BLOCKED]: [code]remaining[/code] units couldn't be unloaded.
##
## **The van bean (view, M1-06/M1-07).** The sim has no character for the van. A
## [CharacterSource] should emit one snapshot per order in transit (position
## interpolated from [member SupplierOrder.ordered_tick] to
## [member SupplierOrder.arrive_tick] along the road to [method SupplyTarget.gate])
## and one standing at the gate while the order [constant SupplierOrder.WAITING].
## Slot: just before economy ([constant TickOrder.ECONOMY] - 100).

## System id (and save key).
const ID: StringName = &"supplier"
## A van left.
const EVENT_DISPATCHED: StringName = &"supplier_dispatched"
## A van reached the gate.
const EVENT_ARRIVED: StringName = &"supplier_arrived"
## Goods were unloaded into a buffer.
const EVENT_DELIVERED: StringName = &"supplier_delivered"
## A van can't unload (reported again every game hour).
const EVENT_BLOCKED: StringName = &"supplier_blocked"
## Entity kind of an order.
const KIND: StringName = &"supplier_order"

var _orders: Dictionary[int, SupplierOrder] = {}
## Units delivered since the world began, by item id.
var delivered_total: Dictionary[StringName, int] = {}


## The supplier of [param world], or null (bare test worlds).
static func of(world: SimWorld) -> SupplierSystem:
	return world.system(ID) as SupplierSystem


## See [method SimSystem.system_id].
func system_id() -> StringName:
	return ID


## See [method SimSystem.order].
func order() -> int:
	return TickOrder.ECONOMY - 100


## Moves vans: arrivals and unloading.
func tick(world: SimWorld, _dt_min: float) -> void:
	_update(world)


## The same as live ticks (the clock already advanced).
func fast_forward(world: SimWorld, _dt_min: float) -> void:
	_update(world)


## The orders not fully delivered, by ascending id.
func orders() -> Array[SupplierOrder]:
	var ids: Array[int] = []
	ids.assign(_orders.keys())
	ids.sort()
	var out: Array[SupplierOrder] = []
	for id: int in ids:
		out.append(_orders[id])
	return out


## The order with entity id [param id], or null.
func order_of(id: int) -> SupplierOrder:
	return _orders.get(id, null)


## Units of [param item] ordered and not unloaded yet.
func pending_units(item: StringName = &"") -> int:
	var n: int = 0
	for o: SupplierOrder in _orders.values():
		if item.is_empty() or o.item == item:
			n += o.remaining
	return n


## Units delivered since the world began: of [param item], or of everything when empty.
func delivered(item: StringName = &"") -> int:
	if not item.is_empty():
		var n: int = delivered_total.get(item, 0)
		return n
	var total: int = 0
	for key: StringName in delivered_total:
		total += delivered_total[key]
	return total


## Dispatches a van with [param qty] of [param item] (already paid with
## [param paid] coins). Called by [BuyFromSupplierCommand]; returns the order.
func place_order(world: SimWorld, item: StringName, qty: int, paid: int) -> SupplierOrder:
	var offer: SupplierDef = world.content.supplier_offer(item)
	var o: SupplierOrder = SupplierOrder.new()
	o.id = world.entities.create(KIND)
	o.item = item
	o.qty = qty
	o.remaining = qty
	o.paid = paid
	o.destination = offer.destination if offer != null else &"hatch"
	o.ordered_tick = world.clock.ticks
	o.arrive_tick = o.ordered_tick + GameClock.ticks_from_minutes(float(world.content.balance().supplier_lead_minutes))
	_orders[o.id] = o
	var data: Dictionary = _data(o)
	data["arrive_tick"] = o.arrive_tick
	data["lead_ticks"] = o.arrive_tick - o.ordered_tick
	world.events.push(EVENT_DISPATCHED, o.id, data)
	return o


## See [method SimSystem.save_state].
func save_state() -> Dictionary:
	var list: Array = []
	for o: SupplierOrder in orders():
		list.append(o.to_dict())
	var counts: Dictionary = {}
	var names: Array[String] = []
	for item: StringName in delivered_total:
		names.append(String(item))
	names.sort()
	for n: String in names:
		counts[n] = delivered_total[StringName(n)]
	return {"orders": list, "delivered": counts}


## See [method SimSystem.load_state].
func load_state(data: Dictionary) -> void:
	_orders = {}
	delivered_total = {}
	for entry: Variant in DataRead.as_array(data.get("orders")):
		var o: SupplierOrder = SupplierOrder.from_dict(DataRead.as_dict(entry))
		_orders[o.id] = o
	var counts: Dictionary = DataRead.as_dict(data.get("delivered"))
	for key: Variant in counts:
		delivered_total[StringName(str(key))] = DataRead.as_int(counts[key])


func _update(world: SimWorld) -> void:
	var now: int = world.clock.ticks
	for o: SupplierOrder in orders():
		if o.state == SupplierOrder.IN_TRANSIT:
			if now < o.arrive_tick:
				continue
			o.state = SupplierOrder.WAITING
			world.events.push(EVENT_ARRIVED, o.id, _data(o))
		_unload(world, o, now)


func _unload(world: SimWorld, o: SupplierOrder, now: int) -> void:
	for b: ItemBuffer in SupplyTarget.buffers(world, o.destination, o.item):
		var stack: ItemStack = ItemStack.of(o.item, o.remaining)
		var units: int = Inventory.put(world, b, stack)
		if units <= 0:
			continue
		o.remaining -= units
		delivered_total[o.item] = delivered_total.get(o.item, 0) + units
		var data: Dictionary = _data(o)
		data["units"] = units
		data["map"] = String(b.map_id)
		data["x"] = b.cell.x
		data["y"] = b.cell.y
		data["done"] = o.remaining <= 0
		world.events.push(EVENT_DELIVERED, o.id, data)
		if o.remaining <= 0:
			break
	if o.remaining <= 0:
		_orders.erase(o.id)
		world.entities.destroy(o.id)
		return
	if o.blocked_since < 0:
		o.blocked_since = now
	if (now - o.blocked_since) % GameClock.TICKS_PER_HOUR == 0:
		var data: Dictionary = _data(o)
		data["remaining"] = o.remaining
		world.events.push(EVENT_BLOCKED, o.id, data)


static func _data(o: SupplierOrder) -> Dictionary:
	return {"item": String(o.item), "qty": o.qty, "dest": String(o.destination)}
