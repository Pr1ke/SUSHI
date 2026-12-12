class_name CustomerFlow
extends RefCounted
## The customer flow (M1-10 design §5): arrivals, the stub pass, the per-group
## states, the watchdog and the closing moment. [RestaurantSystem.tick] runs
## [method step] per restaurant after it updates the open state; [method close]
## runs when the clock closes a restaurant. The state handlers live in
## [class CustomerStates]; groups are handled by id, members by index; events
## carry the group id and [code]map[/code].
## [codeblock]
## CustomerFlow.step(world, system, r, 0.12)             # one tick
## CustomerFlow.serve(world, &"shack", 3, 1.0, 100.0)    # M1-11's seam
## [/codeblock]

## Events pushed by the flow (entity = the group id, data always has [code]map[/code]).
const EVENT_ARRIVED: StringName = &"customer_arrived"
## Pushed when a group reaches its seats.
const EVENT_SEATED: StringName = &"customer_seated"
## Pushed when a seated group has ordered.
const EVENT_ORDERED: StringName = &"customer_ordered"
## Pushed when a group turns impatient (queue or serve wait).
const EVENT_IMPATIENT: StringName = &"customer_impatient"
## Pushed when a plate is served.
const EVENT_SERVED: StringName = &"customer_served"
## Pushed when a group pays.
const EVENT_PAID: StringName = &"customer_paid"
## Pushed when a group leaves for good.
const EVENT_LEFT: StringName = &"customer_left"
## Pushed when a review is posted (design §7).
const EVENT_REVIEW_POSTED: StringName = &"review_posted"


## Runs one tick of the flow for restaurant [param r] ([param dt_min] = 0.12):
## arrivals on each new whole minute, the stub pass, then the states in design §5
## order (walk, queue, seat, order, wait, eat, leave, watchdog). [param
## minute_of_day] is the whole minute the flow acts on (the clock's, or one of
## the fast-forward sub-steps' design §9).
static func step(world: SimWorld, system: RestaurantSystem, r: RestaurantState, dt_min: float,
		minute_of_day: int) -> void:
	_arrivals(world, system, r, minute_of_day)
	_stub(world, system, r)
	for g: CustomerGroup in r.groups.duplicate():
		CustomerStates.tick_group(world, system, r, g, dt_min)
	_watchdog(world, system, r)


## Sends the QUEUED groups home when the restaurant closes (design §5): they
## leave with reason [code]closed[/code]; seated groups carry on.
static func close(world: SimWorld, system: RestaurantSystem, r: RestaurantState) -> void:
	for g: CustomerGroup in r.groups.duplicate():
		if g.state != CustomerGroup.QUEUED:
			continue
		r.stats.closed_out += 1
		CustomerStates.enter_leaving(world, system, r, g, &"closed")


## One group of [param segment] with [param size] members, spawned straight into
## the queue at the entry tile (the arrival generator's spawn; design §5). The
## caller checks the customer total and the free queue tiles (design §5).
static func spawn(world: SimWorld, system: RestaurantSystem, r: RestaurantState, segment: StringName,
		size: int) -> CustomerGroup:
	var entry: Vector2i = system.entry_of(world, r.map_id)
	var group: CustomerGroup = CustomerGroup.new()
	group.id = world.entities.create(CustomerGroup.ENTITY_KIND)
	group.map_id = r.map_id
	group.segment = segment
	group.state = CustomerGroup.QUEUED
	for i: int in size:
		var member: Customer = Customer.new()
		member.id = world.entities.create(Customer.ENTITY_KIND)
		if entry.x >= 0:
			member.pos_curr = Vector2(entry) + Vector2(0.5, 0.5)
		group.members.append(member)
	r.groups.append(group)
	r.stats.arrived += 1
	world.events.push(EVENT_ARRIVED, group.id, {"map": String(r.map_id), "segment": String(segment), "size": size})
	CustomerStates.assign_queue(world, system, r)
	return group


## The oldest open ticket for [param dish] in restaurant [param r], or null.
static func oldest_ticket(r: RestaurantState, dish: StringName) -> Ticket:
	for t: Ticket in r.tickets:
		if t.dish == dish:
			return t
	return null


## Serves the ticket [param ticket_id] of restaurant [param map_id] with
## [param quality] (0..1) and [param freshness] (0..100) (design §5b): the member
## is marked served, the ticket leaves, [member RestaurantStats.served_plates]
## grows and [constant EVENT_SERVED] is pushed. False when the ticket is unknown.
static func serve(world: SimWorld, map_id: StringName, ticket_id: int, quality: float, freshness: float) -> bool:
	var r: RestaurantState = RestaurantSystem.peek(world, map_id)
	if r == null:
		return false
	var ticket: Ticket = null
	for t: Ticket in r.tickets:
		if t.id == ticket_id:
			ticket = t
			break
	if ticket == null:
		return false
	var group: CustomerGroup = group_of(r, ticket.group)
	if group != null and ticket.member >= 0 and ticket.member < group.members.size():
		var member: Customer = group.members[ticket.member]
		member.served = true
		member.quality = clampf(quality, 0.0, 1.0)
		member.freshness = clampf(freshness, 0.0, 100.0)
	r.tickets.erase(ticket)
	r.stats.served_plates += 1
	world.events.push(EVENT_SERVED, ticket.group, {"map": String(map_id), "ticket": ticket_id,
			"dish": String(ticket.dish)})
	return true


## The group of entity id [param group_id] in [param r], or null.
static func group_of(r: RestaurantState, group_id: int) -> CustomerGroup:
	for g: CustomerGroup in r.groups:
		if g.id == group_id:
			return g
	return null


# --- arrivals --------------------------------------------------------------------------


## Spawns the groups of the whole minute [param minute_of_day] while the
## restaurant is open then (design §5): [method CustomerArrivals.
## groups_this_minute], then [method spawn] per group when the customer total
## and the queue allow it.
static func _arrivals(world: SimWorld, system: RestaurantSystem, r: RestaurantState,
		minute_of_day: int) -> void:
	if not RestaurantHours.is_open(r.opening_hours, minute_of_day):
		r.arrival_minute = -1
		return
	var minute: int = minute_of_day
	if minute == r.arrival_minute:
		return
	r.arrival_minute = minute
	for pair: Array in CustomerArrivals.groups_this_minute(world, r, minute):
		var def: CustomerDef = pair[0]
		var size: int = pair[1]
		if not has_room(world, system, r, size):
			r.stats.turned_away += 1
			world.events.push(EVENT_LEFT, EntityStore.NONE, {"map": String(r.map_id), "reason": "full"})
			continue
		spawn(world, system, r, def.id, size)


## True when a group of [param size] members still fits: the customer total stays
## within [member CustomerTuning.max_customers] and the queue line has at least
## [param size] free tiles (design §5). Checked by [method _arrivals] and by
## [class DebugSpawnCustomersCommand] before [method spawn].
static func has_room(world: SimWorld, system: RestaurantSystem, r: RestaurantState, size: int) -> bool:
	var tuning: CustomerTuning = world.content.balance().customers
	var customers: int = world.entities.count_of_kind(Customer.ENTITY_KIND)
	var queue_free: int = CustomerStates.queue_tiles(world, system, r).size() \
			- CustomerStates.queued_members(r)
	return customers + size <= tuning.max_customers and size <= queue_free


# --- the stub pass ---------------------------------------------------------------------


## Serves every open ticket older than the stub's [code]minutes[/code], oldest
## first (design §6), until none is left. A ticket's age is its group's
## [member CustomerGroup.wait_min] (the time since the order), not ticks:
## [member SimWorld.tick] doesn't move inside the fast-forward sub-steps.
static func _stub(world: SimWorld, _system: RestaurantSystem, r: RestaurantState) -> void:
	if r.stub_pass.is_empty():
		return
	var minutes: float = DataRead.as_float(r.stub_pass.get("minutes"))
	if minutes <= 0.0:
		r.stub_pass = {}
		return
	var quality: float = DataRead.as_float(r.stub_pass.get("quality"), 1.0)
	var freshness: float = DataRead.as_float(r.stub_pass.get("freshness"), 100.0)
	var served: Array[Ticket] = r.tickets.duplicate()
	served.sort_custom(func(a: Ticket, b: Ticket) -> bool: return a.id < b.id)
	for t: Ticket in served:
		var group: CustomerGroup = group_of(r, t.group)
		var age_min: float = group.wait_min if group != null else minutes
		if age_min < minutes:
			continue
		serve(world, r.map_id, t.id, quality, freshness)


# --- the watchdog ----------------------------------------------------------------------


## The watchdog (design §5 step 8): a group older than max_stay_minutes that is
## not LEAVING goes LEAVING with reason [code]stuck[/code]; a LEAVING group older
## than max_stay_minutes + 30 is removed on the spot.
static func _watchdog(world: SimWorld, system: RestaurantSystem, r: RestaurantState) -> void:
	var tuning: CustomerTuning = world.content.balance().customers
	for g: CustomerGroup in r.groups.duplicate():
		if g.state == CustomerGroup.LEAVING:
			if g.age_min > tuning.max_stay_minutes + 30.0:
				CustomerStates.remove(world, r, g)
			continue
		if g.age_min > tuning.max_stay_minutes:
			r.stats.stuck += 1
			CustomerStates.enter_leaving(world, system, r, g, &"stuck")
