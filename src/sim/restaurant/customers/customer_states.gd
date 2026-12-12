class_name CustomerStates
extends RefCounted
## The per-group state handlers of the customer flow (M1-10 design §5), split
## out of [class CustomerFlow] to keep both files short: [method tick_group]
## walks the members and runs one state; [method enter_leaving] and
## [method remove] are the transitions every handler and [class CustomerFlow]
## share. Groups are handled by id, members by index.

## One group's turn this tick: walk first, then its state.
static func tick_group(world: SimWorld, system: RestaurantSystem, r: RestaurantState, g: CustomerGroup,
		dt: float) -> void:
	var grid: PathGrid = system.path_grid(world, g.map_id)
	var speed: float = world.content.balance().customers.walk_tiles_per_min
	for member: Customer in g.members:
		CustomerWalk.walk(world, grid, member, speed * dt)
	g.state_min += dt
	g.age_min += dt
	match g.state:
		CustomerGroup.QUEUED:
			queued(world, system, r, g, dt)
		CustomerGroup.TO_SEAT:
			to_seat(world, system, r, g)
		CustomerGroup.ORDERING:
			ordering(world, system, r, g)
		CustomerGroup.WAITING:
			waiting(world, system, r, g, dt)
		CustomerGroup.EATING:
			eating(world, system, r, g)
		CustomerGroup.LEAVING:
			leaving(world, system, r, g)


## QUEUED: patience, impatience, and the seating pass (design §5 step 2).
static func queued(world: SimWorld, system: RestaurantSystem, r: RestaurantState, g: CustomerGroup,
		dt: float) -> void:
	g.queue_min += dt
	var segment: CustomerDef = world.content.customer(g.segment)
	var patience: float = segment.patience_minutes if segment != null else 0.0
	var tuning: CustomerTuning = world.content.balance().customers
	if not g.impatient and g.queue_min >= (1.0 - tuning.impatient_at) * patience:
		g.impatient = true
		world.events.push(CustomerFlow.EVENT_IMPATIENT, g.id, {"map": String(r.map_id)})
	if g.queue_min >= patience:
		r.stats.left_patience += 1
		enter_leaving(world, system, r, g, &"patience")
		return
	try_seat(world, system, r, g)


## TO_SEAT: members that reached their approach tile snap onto the seat; when all
## are seated the group starts ORDERING (design §5 step 3).
static func to_seat(world: SimWorld, system: RestaurantSystem, r: RestaurantState, g: CustomerGroup) -> void:
	var structure: PlacedStructure = world.map(g.map_id).structure(g.seat_structure)
	if structure == null:
		enter_leaving(world, system, r, g, &"stuck")
		return
	var seats: Array[Seat] = CustomerSeating.seats_of(world, structure)
	var all_seated: bool = true
	for i: int in g.members.size():
		var member: Customer = g.members[i]
		if CustomerWalk.arrived(member):
			var seat: Seat = seats[g.seat_indexes[i]]
			member.pos_curr = Vector2(seat.cell) + Vector2(0.5, 0.5)
			member.pos_prev = member.pos_curr
			member.facing = seat.facing
			continue
		all_seated = false
	if all_seated:
		g.state = CustomerGroup.ORDERING
		g.state_min = 0.0
		r.stats.seated += 1
		world.events.push(CustomerFlow.EVENT_SEATED, g.id, {"map": String(r.map_id), "structure": g.seat_structure})


## ORDERING: after order_minutes every member orders and gets a ticket; when
## nobody could order the group leaves with reason no_dish (design §5 step 4).
static func ordering(world: SimWorld, system: RestaurantSystem, r: RestaurantState, g: CustomerGroup) -> void:
	if g.state_min < world.content.balance().customers.order_minutes:
		return
	var dishes: Array[StringName] = []
	var ordered: int = 0
	for i: int in g.members.size():
		var dish: StringName = CustomerMenu.order(world, r, g, g.members[i], i)
		if dish.is_empty():
			continue
		ordered += 1
		dishes.append(dish)
	if ordered == 0:
		r.stats.no_dish += 1
		enter_leaving(world, system, r, g, &"no_dish")
		return
	g.state = CustomerGroup.WAITING
	g.state_min = 0.0
	world.events.push(CustomerFlow.EVENT_ORDERED, g.id, {"map": String(r.map_id), "dishes": dishes})


## WAITING: the serve wait, impatience, walking out, and EATING when every ticket
## is served (design §5 step 5).
static func waiting(world: SimWorld, system: RestaurantSystem, r: RestaurantState, g: CustomerGroup,
		dt: float) -> void:
	g.wait_min += dt
	var tuning: CustomerTuning = world.content.balance().customers
	if not g.impatient and g.wait_min >= (1.0 - tuning.impatient_at) * tuning.serve_wait_max_minutes:
		g.impatient = true
		world.events.push(CustomerFlow.EVENT_IMPATIENT, g.id, {"map": String(r.map_id)})
	if g.wait_min >= tuning.serve_wait_max_minutes:
		r.stats.walked_out += 1
		cancel_tickets(r, g)
		enter_leaving(world, system, r, g, &"walkout")
		return
	var all_served: bool = true
	for member: Customer in g.members:
		if member.ticket != 0 and not member.served:
			all_served = false
	if all_served:
		g.state = CustomerGroup.EATING
		g.state_min = 0.0


## EATING: after eat_minutes the group pays, rates and leaves (design §5 step 6).
static func eating(world: SimWorld, system: RestaurantSystem, r: RestaurantState, g: CustomerGroup) -> void:
	if g.state_min < world.content.balance().customers.eat_minutes:
		return
	pay(world, r, g)
	r.stats.ate += 1
	enter_leaving(world, system, r, g, &"done")


## LEAVING: walk to the entry tile; when all are there the group is removed
## (design §5 step 7).
static func leaving(world: SimWorld, system: RestaurantSystem, r: RestaurantState, g: CustomerGroup) -> void:
	var entry: Vector2i = CustomerSeating.entry_tile(world, world.map(g.map_id),
			system.path_grid(world, g.map_id))
	var all_there: bool = true
	for member: Customer in g.members:
		if CustomerWalk.arrived(member):
			if entry.x >= 0 and CustomerWalk.cell_of(member) != entry:
				CustomerWalk.send_to(world, system, member, g.map_id, entry)
				all_there = false
			continue
		all_there = false
	if all_there:
		remove(world, r, g)


# --- transitions ------------------------------------------------------------------------


## The seating pass of design §5 step 2: [method CustomerSeating.find_seats]
## for [param g]; on success the group goes TO_SEAT, every member paths to its
## seat's first reachable approach tile, and the queue shifts forward.
static func try_seat(world: SimWorld, system: RestaurantSystem, r: RestaurantState, g: CustomerGroup) -> void:
	var grid: WorldGrid = world.map(r.map_id)
	var path_grid: PathGrid = system.path_grid(world, r.map_id)
	var entry: Vector2i = CustomerSeating.entry_tile(world, grid, path_grid)
	if entry.x < 0:
		return
	var found: Dictionary = CustomerSeating.find_seats(world, r, grid, path_grid, g, entry)
	if found.is_empty():
		return
	var structure_id: int = found.get("structure", 0)
	var seats: Array[Seat] = CustomerSeating.seats_of(world, world.map(r.map_id).structure(structure_id))
	g.seat_structure = structure_id
	var indexes: Array[int] = []
	for value: Variant in found.get("indexes", []):
		indexes.append(value)
	g.seat_indexes = indexes
	g.state = CustomerGroup.TO_SEAT
	g.state_min = 0.0
	for i: int in g.members.size():
		var member: Customer = g.members[i]
		member.seat = i
		CustomerWalk.send_any(world, system, member, g.map_id, seats[int(g.seat_indexes[i])].approach)
	assign_queue(world, system, r)


## Sends the members of the queued groups onto their queue tiles, in queue order
## (design §5: the tiles shift forward when a group in front leaves for a seat).
static func assign_queue(world: SimWorld, system: RestaurantSystem, r: RestaurantState) -> void:
	var tiles: Array[Vector2i] = queue_tiles(world, system, r)
	var index: int = 0
	for g: CustomerGroup in queued_groups(r):
		for member: Customer in g.members:
			if index >= tiles.size():
				break
			CustomerWalk.send_to(world, system, member, g.map_id, tiles[index])
			index += 1


## The group pays for its served members (design §5 step 6): the sum of
## [method RestaurantState.price_of] into the wallet as [code]sales[/code].
static func pay(world: SimWorld, r: RestaurantState, g: CustomerGroup) -> void:
	var total: int = 0
	for member: Customer in g.members:
		if member.served and not member.dish.is_empty():
			total += r.price_of(world, member.dish)
	if total <= 0:
		return
	WalletSystem.add(world, total, &"sales")
	r.stats.revenue += float(total)
	world.events.push(CustomerFlow.EVENT_PAID, g.id, {"map": String(r.map_id), "coins": total})


## Enters LEAVING with [param reason]: the seats are free, the satisfaction is
## scored for the reasons that get one (design §5 step 7, §7), and every member
## paths from its cell to the entry tile.
static func enter_leaving(world: SimWorld, system: RestaurantSystem, r: RestaurantState, g: CustomerGroup,
		reason: StringName) -> void:
	g.leave_reason = reason
	g.state = CustomerGroup.LEAVING
	g.state_min = 0.0
	g.seat_structure = 0
	g.seat_indexes = [] as Array[int]
	if reason != &"patience" and reason != &"closed" and reason != &"full":
		g.satisfaction = CustomerSatisfaction.score(world, r, g)
	var entry: Vector2i = CustomerSeating.entry_tile(world, world.map(g.map_id), system.path_grid(world, g.map_id))
	for member: Customer in g.members:
		member.seat = -1
		CustomerWalk.send_to(world, system, member, g.map_id, entry)
	if reason == &"done" or reason == &"walkout":
		CustomerSatisfaction.review(world, r, g)


## Destroys the group's entities and removes it from the restaurant; pushes
## [constant CustomerFlow.EVENT_LEFT] (design §5 step 7).
static func remove(world: SimWorld, r: RestaurantState, g: CustomerGroup) -> void:
	for member: Customer in g.members:
		world.entities.destroy(member.id)
	world.entities.destroy(g.id)
	r.groups.erase(g)
	world.events.push(CustomerFlow.EVENT_LEFT, g.id, {"map": String(r.map_id), "reason": String(g.leave_reason),
			"satisfaction": g.satisfaction})


## Cancels the group's open tickets (walkout, design §5 step 5).
static func cancel_tickets(r: RestaurantState, g: CustomerGroup) -> void:
	var keep: Array[Ticket] = []
	for t: Ticket in r.tickets:
		if t.group == g.id:
			continue
		keep.append(t)
	r.tickets = keep


# --- queue helpers ----------------------------------------------------------------------


## The groups queued in line, in queue order (id order).
static func queued_groups(r: RestaurantState) -> Array[CustomerGroup]:
	var out: Array[CustomerGroup] = []
	for g: CustomerGroup in r.groups:
		if g.state == CustomerGroup.QUEUED:
			out.append(g)
	out.sort_custom(func(a: CustomerGroup, b: CustomerGroup) -> bool: return a.id < b.id)
	return out


## The members standing in the queue right now.
static func queued_members(r: RestaurantState) -> int:
	var n: int = 0
	for g: CustomerGroup in r.groups:
		if g.state == CustomerGroup.QUEUED:
			n += g.size()
	return n


## The queue line of the restaurant's map.
static func queue_tiles(world: SimWorld, system: RestaurantSystem, r: RestaurantState) -> Array[Vector2i]:
	var grid: WorldGrid = world.map(r.map_id)
	var path_grid: PathGrid = system.path_grid(world, r.map_id)
	var entry: Vector2i = CustomerSeating.entry_tile(world, grid, path_grid)
	return CustomerSeating.queue_tiles(path_grid, entry, world.content.balance().customers.queue_tiles)
