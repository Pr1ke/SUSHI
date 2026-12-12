extends GutTest
## M1-10: the customer flow (design §5): arrivals, queue, seats, ordering,
## waiting, eating, paying, leaving; plus the closing moment, the queue order
## and the seat snapping.
##
## Every test stops the natural arrivals ([method CustomerTestSupport.stop_arrivals]
## sets the arrival scale to 0), so it sees only the groups it spawned. Tests
## that wait for a state use [method CustomerTestSupport.advance_until], never a
## fixed tick count: walking from the door to a seat takes minutes at
## walk_tiles_per_min.

const SHACK: StringName = NewGame.SHACK
## Stub pass quality/freshness used by the tests that serve.
const STUB_QUALITY: float = 0.8
const STUB_FRESH: float = 90.0


var world: SimWorld


func before_each() -> void:
	world = CustomerTestSupport.world(5)
	CustomerTestSupport.stop_arrivals(world)


func _r() -> RestaurantState:
	return CustomerTestSupport.restaurant(world)


func _system() -> RestaurantSystem:
	return RestaurantSystem.of(world)


func _stub(minutes: float) -> void:
	_r().stub_pass = {"minutes": minutes, "quality": STUB_QUALITY, "freshness": STUB_FRESH}


func _queue_tiles() -> Array[Vector2i]:
	var grid: WorldGrid = world.map(SHACK)
	var path_grid: PathGrid = _system().path_grid(world, SHACK)
	var entry: Vector2i = CustomerSeating.entry_tile(world, grid, path_grid)
	return CustomerSeating.queue_tiles(path_grid, entry, world.content.balance().customers.queue_tiles)


## A local group of 1 walks in, sits at the counter, orders, is served, eats,
## pays and leaves; every counter of the card moves and every event fires.
func test_a_full_visit() -> void:
	_stub(1.0)
	var before_coins: int = CustomerTestSupport.coins(world)
	var g: CustomerGroup = CustomerTestSupport.spawn(world, &"local", 1)
	var fired: Dictionary[StringName, bool] = {&"customer_arrived": false, &"customer_seated": false,
			&"customer_ordered": false, &"customer_served": false, &"customer_paid": false, &"customer_left": false}
	for _e: SimEvent in world.events.of_type(&"customer_arrived"):
		fired[&"customer_arrived"] = true
	# 1 walk + 1 order + 1 serve wait + 12 eat + walk out: 40 game minutes is plenty.
	for i: int in GameClock.ticks_from_minutes(40):
		world.step()
		for e: SimEvent in world.events.items():
			if fired.has(e.type):
				fired[e.type] = true
		if not _r().groups.has(g):
			break
	assert_false(_r().groups.has(g), "the group is gone")
	var stats: RestaurantStats = _r().stats
	assert_eq(stats.seated, 1, "seated")
	assert_eq(stats.served_plates, 1, "served_plates")
	assert_eq(stats.ate, 1, "ate")
	var dish: StringName = g.members[0].dish
	assert_false(dish.is_empty(), "the guest ordered a dish")
	var price: int = world.content.dish(dish).base_price
	assert_eq(CustomerTestSupport.coins(world) - before_coins, price, "coins up by the ordered dish's price")
	assert_eq(stats.revenue, price, "revenue")
	var ledger: Ledger = WalletSystem.of(world).ledger
	assert_eq(ledger.total(&"sales"), price, "a sales ledger entry")
	for type: StringName in fired.keys():
		assert_true(fired[type], "the %s event fired" % type)


## Without a stub pass the group walks out after serve_wait_max_minutes.
func test_walkout_without_stub() -> void:
	CustomerTestSupport.stock_shack(world)   # no dish sold out (M1-11)
	var before_coins: int = CustomerTestSupport.coins(world)
	var g: CustomerGroup = CustomerTestSupport.spawn(world, &"local", 1)
	var wait_max: float = world.content.balance().customers.serve_wait_max_minutes
	var walked_out: bool = CustomerTestSupport.advance_until(world,
			func() -> bool: return _r().stats.walked_out > 0 and not _r().groups.has(g), wait_max + 20.0)
	assert_true(walked_out, "the group walked out")
	assert_eq(_r().stats.walked_out, 1, "walked_out")
	assert_eq(CustomerTestSupport.coins(world), before_coins, "no coins")
	assert_eq(_r().tickets.size(), 0, "its tickets are gone")


## With all 6 seats taken, a new group waits, turns impatient and leaves at its
## patience; left_patience is 1. Tables are exclusive, so the six seats fill as
## four solo groups on the counter and one group of 2 on the table. No stub
## pass: the seated groups keep their seats until they walk out (serve_wait_max),
## past the patience of the queued group.
func test_queue_patience() -> void:
	CustomerTestSupport.stock_shack(world)   # no dish sold out (M1-11)
	for i: int in 4:
		CustomerTestSupport.spawn(world, &"local", 1)   # the counter, seat by seat
	CustomerTestSupport.spawn(world, &"local", 2)      # the table, both seats
	CustomerTestSupport.advance(world, 2)
	var g: CustomerGroup = CustomerTestSupport.spawn(world, &"local", 1)
	var patience: float = world.content.customer(&"local").patience_minutes
	var saw_impatient: bool = false
	var left: bool = false
	for i: int in GameClock.ticks_from_minutes(patience + 5):
		world.step()
		saw_impatient = saw_impatient or world.events.of_type(&"customer_impatient").size() > 0
		left = not _r().groups.has(g)
		if left:
			break
	assert_true(saw_impatient, "a customer_impatient event fired")
	assert_eq(_r().stats.left_patience, 1, "left_patience")
	assert_true(left, "the queued group left")


## A family of 4 can't fit at the table (2 seats), so it takes the counter when
## all 4 counter seats are free.
func test_family_of_four_takes_the_counter() -> void:
	_stub(1.0)
	var g: CustomerGroup = CustomerTestSupport.spawn(world, &"family", 4)
	var seated: bool = CustomerTestSupport.advance_until(world,
			func() -> bool: return g.state != CustomerGroup.QUEUED, 10.0)
	assert_true(seated, "seats found")
	var structure: PlacedStructure = world.map(SHACK).structure(g.seat_structure)
	assert_not_null(structure)
	var def: BuildingDef = world.content.building(structure.def_id)
	assert_eq(def.seat_kind, &"counter", "the counter, not the table")
	assert_eq(g.seat_indexes, [0, 1, 2, 3] as Array[int], "all four counter seats")


## Closing sends the queue home (closed_out), while seated groups finish their
## meal. [method CustomerFlow.close] is called directly here; the real transition
## is covered by the lunch integration test.
func test_closing_sends_the_queue_home() -> void:
	_stub(1.0)
	for i: int in 4:                         # the counter, seat by seat
		CustomerTestSupport.spawn(world, &"local", 1)
	CustomerTestSupport.spawn(world, &"local", 2)      # the table, both seats
	var all_seated: bool = CustomerTestSupport.advance_until(world,
			func() -> bool: return _r().stats.seated == 5, 30.0)
	assert_true(all_seated, "all five groups are seated")
	for i: int in 3:                         # three groups with nowhere to sit
		CustomerTestSupport.spawn(world, &"local", 1)
	CustomerFlow.close(world, _system(), _r())
	assert_eq(_r().stats.closed_out, 3, "closed_out")
	for g: CustomerGroup in _r().groups:
		assert_ne(g.state, CustomerGroup.QUEUED, "no group left in the queue")
	var everyone_gone: bool = CustomerTestSupport.advance_until(world,
			func() -> bool: return _r().groups.is_empty(), 60.0)
	assert_true(everyone_gone, "everyone is gone")
	assert_eq(_r().stats.ate, 5, "the seated groups finished")


## Every member of a seated group stands on its seat cell.
func test_seated_members_stand_on_their_seats() -> void:
	_stub(1.0)
	var g: CustomerGroup = CustomerTestSupport.spawn(world, &"local", 1)
	var seated: bool = CustomerTestSupport.advance_until(world,
			func() -> bool: return g.state == CustomerGroup.WAITING, 30.0)
	assert_true(seated, "seated and waiting")
	var seats: Array[Seat] = CustomerSeating.seats_of(world, world.map(SHACK).structure(g.seat_structure))
	for i: int in g.members.size():
		var seat: Seat = seats[g.seat_indexes[i]]
		var centre: Vector2 = Vector2(seat.cell) + Vector2(0.5, 0.5)
		assert_eq(g.members[i].pos_curr, centre, "member stands on the seat cell")


## The queue is drawn in order: the second group's members stand on the tiles
## right after the first group's. Five groups of 1 fill the six seats (one takes
## the table, four the counter), so the next two groups of 2 have to queue.
func test_queue_draws_in_order() -> void:
	_stub(1.0)
	for i: int in 5:
		CustomerTestSupport.spawn(world, &"local", 1)
	var five_seated: bool = CustomerTestSupport.advance_until(world,
			func() -> bool: return _r().stats.seated == 5, 30.0)
	assert_true(five_seated, "the five groups are seated")
	var first: CustomerGroup = CustomerTestSupport.spawn(world, &"local", 2)
	var second: CustomerGroup = CustomerTestSupport.spawn(world, &"local", 2)
	var on_tiles: bool = CustomerTestSupport.advance_until(world, func() -> bool:
		var line: Array[Vector2i] = _queue_tiles()
		for i: int in first.members.size():
			if not _on_tile(first.members[i], line[i]):
				return false
		for i: int in second.members.size():
			if not _on_tile(second.members[i], line[2 + i]):
				return false
		return true, 30.0)
	assert_true(on_tiles, "both groups walked onto their queue tiles")
	var tiles: Array[Vector2i] = _queue_tiles()
	assert_gt(tiles.size(), 3, "the queue line of the shack")
	for i: int in first.members.size():
		assert_eq(CustomerWalk.cell_of(first.members[i]), tiles[i], "first group on its tiles")
	for i: int in second.members.size():
		assert_eq(CustomerWalk.cell_of(second.members[i]), tiles[2 + i], "second group after it")


## M1-10 view packet: the debug spawn command queues three groups of 2 in
## arrival order, exactly like the natural arrivals. Five groups of 1 take the
## six seats first, so the spawned groups have to wait at the door.
func test_debug_spawn_customers_queues_in_order() -> void:
	_stub(1.0)
	for i: int in 5:
		CustomerTestSupport.spawn(world, &"local", 1)
	var five_seated: bool = CustomerTestSupport.advance_until(world,
			func() -> bool: return _r().stats.seated == 5, 30.0)
	assert_true(five_seated, "the five groups are seated")
	var reason: String = GridTestSupport.run(world, DebugSpawnCustomersCommand.new(SHACK, &"local", 2, 3))
	assert_eq(reason, "", "the command is accepted")
	assert_eq(_r().groups.size(), 8, "three groups on top of the five seated")
	var queued: bool = CustomerTestSupport.advance_until(world, func() -> bool:
		return CustomerStates.queued_members(_r()) == 6, 30.0)
	assert_true(queued, "all six members reach the queue line")
	var tiles: Array[Vector2i] = _queue_tiles()
	var on_tiles: bool = CustomerTestSupport.advance_until(world, func() -> bool:
		var line: Array[Vector2i] = _queue_tiles()
		for g: CustomerGroup in CustomerStates.queued_groups(_r()):
			for i: int in g.members.size():
				if not _on_tile(g.members[i], line[i]):
					return false
		return true, 30.0)
	assert_true(on_tiles, "the spawned groups stand on their queue tiles")
	var index: int = 0
	for g: CustomerGroup in CustomerStates.queued_groups(_r()):
		for i: int in g.members.size():
			@warning_ignore("integer_division")
			var group_no: int = (index + 1) / 2   # groups of 2: the 1st tile is group 1
			assert_eq(CustomerWalk.cell_of(g.members[i]), tiles[index],
					"group %d member %d on queue tile %d" % [group_no, i + 1, index])
			index += 1


## The command validates the map, the segment, the size and the count.
func test_debug_spawn_customers_validation() -> void:
	assert_ne(GridTestSupport.run(world, DebugSpawnCustomersCommand.new(NewGame.FARM, &"local", 2, 1)),
			"", "the farm is not an interior")
	assert_ne(GridTestSupport.run(world, DebugSpawnCustomersCommand.new(SHACK, &"nope", 2, 1)),
			"", "unknown segment")
	assert_ne(GridTestSupport.run(world, DebugSpawnCustomersCommand.new(SHACK, &"local", 0, 1)),
			"", "size below 1")
	assert_ne(GridTestSupport.run(world, DebugSpawnCustomersCommand.new(SHACK, &"local", 9, 1)),
			"", "size above 8")
	assert_ne(GridTestSupport.run(world, DebugSpawnCustomersCommand.new(SHACK, &"local", 2, 21)),
			"", "count above 20")


## True when [param member] stands on the centre of [param tile].
func _on_tile(member: Customer, tile: Vector2i) -> bool:
	return member.pos_curr.distance_to(Vector2(tile) + Vector2(0.5, 0.5)) < 0.01


## A member standing in the queue has pos_prev == pos_curr after a tick, so the
## view's interpolation between them doesn't jitter (P04b review).
func test_a_member_standing_still_does_not_jitter() -> void:
	for i: int in 4:
		CustomerTestSupport.spawn(world, &"local", 1)   # the counter, seat by seat
	CustomerTestSupport.spawn(world, &"local", 2)      # the table, both seats
	var g: CustomerGroup = CustomerTestSupport.spawn(world, &"local", 1)
	var member: Customer = g.members[0]
	var stood: bool = CustomerTestSupport.advance_until(world,
			func() -> bool: return g.state == CustomerGroup.QUEUED and CustomerWalk.arrived(member), 10.0)
	assert_true(stood, "the last group stands in the queue")
	world.step()
	assert_eq(g.state, CustomerGroup.QUEUED, "still queued")
	assert_eq(member.pos_prev, member.pos_curr, "no stale previous position")
