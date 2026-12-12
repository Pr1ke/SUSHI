extends GutTest
## M1-10: the customer state classes ([Customer], [CustomerGroup], [Ticket],
## [Review], [RestaurantStats]) round-trip through to_dict/from_dict with equal
## dicts, and a RestaurantState with customers, tickets, reviews and stats survives
## a save round trip; an old dict without the new keys loads as empty.

var world: SimWorld


func before_each() -> void:
	world = NewGame.create_world(5)


func _customer(id: int, pos: Vector2) -> Customer:
	var c: Customer = Customer.new()
	c.id = id
	c.pos_prev = pos
	c.pos_curr = pos + Vector2(0.25, 0.0)
	c.facing = Vector2(0, -1)
	c.path = [Vector2i(3, 4), Vector2i(3, 5)]
	c.path_index = 1
	c.seat = 2
	c.dish = &"salmon_nigiri"
	c.ticket = 7
	c.served = true
	c.quality = 0.85
	c.freshness = 92.5
	c.first_pick_sold_out = true
	return c


func _group(id: int) -> CustomerGroup:
	var g: CustomerGroup = CustomerGroup.new()
	g.id = id
	g.map_id = &"shack"
	g.segment = &"local"
	g.state = CustomerGroup.TO_SEAT
	g.members = [_customer(11, Vector2(9.5, 10.5)), _customer(12, Vector2(10.5, 10.5))]
	g.seat_structure = 3
	g.seat_indexes = [0, 1]
	g.state_min = 0.7
	g.age_min = 4.25
	g.queue_min = 2.5
	g.wait_min = 1.125
	g.impatient = true
	g.satisfaction = 81.5
	g.leave_reason = &""
	return g


func test_customer_round_trips() -> void:
	var c: Customer = _customer(11, Vector2(9.5, 10.5))
	var d: Dictionary = c.to_dict()
	var back: Customer = Customer.from_dict(d)
	assert_eq(back.to_dict(), d, "the dicts are equal")
	assert_eq(back.id, 11)
	assert_eq(back.pos_curr, Vector2(9.75, 10.5))
	assert_eq(back.facing, Vector2(0, -1))
	assert_eq(back.path, [Vector2i(3, 4), Vector2i(3, 5)])
	assert_eq(back.path_index, 1)
	assert_eq(back.seat, 2)
	assert_eq(back.dish, &"salmon_nigiri")
	assert_eq(back.ticket, 7)
	assert_true(back.served)
	assert_eq(back.quality, 0.85)
	assert_eq(back.freshness, 92.5)
	assert_true(back.first_pick_sold_out)


func test_group_round_trips() -> void:
	var g: CustomerGroup = _group(21)
	var d: Dictionary = g.to_dict()
	var back: CustomerGroup = CustomerGroup.from_dict(d)
	assert_eq(back.to_dict(), d, "the dicts are equal")
	assert_eq(back.size(), 2)
	assert_eq(back.id, 21)
	assert_eq(back.map_id, &"shack")
	assert_eq(back.segment, &"local")
	assert_eq(back.state, CustomerGroup.TO_SEAT)
	assert_eq(back.seat_structure, 3)
	assert_eq(back.seat_indexes, [0, 1])
	assert_eq(back.state_min, 0.7)
	assert_eq(back.age_min, 4.25)
	assert_eq(back.queue_min, 2.5)
	assert_eq(back.wait_min, 1.125)
	assert_true(back.impatient)
	assert_eq(back.satisfaction, 81.5)
	assert_eq(back.members[1].id, 12)


func test_ticket_and_review_round_trip() -> void:
	var t: Ticket = Ticket.new()
	t.id = 7
	t.dish = &"kappa_maki"
	t.group = 21
	t.member = 1
	t.tick = 12345
	assert_eq(Ticket.from_dict(t.to_dict()).to_dict(), t.to_dict())
	var v: Review = Review.new()
	v.tick = 999
	v.day = 3
	v.segment = &"family"
	v.size = 4
	v.score = 76.5
	v.stars = 4
	v.dishes = [&"kappa_maki", &"salmon_nigiri"]
	v.low = &"wait"
	assert_eq(Review.from_dict(v.to_dict()).to_dict(), v.to_dict())


func test_stats_round_trips() -> void:
	var s: RestaurantStats = RestaurantStats.new()
	s.arrived = 12
	s.seated = 11
	s.served_plates = 30
	s.ate = 10
	s.left_patience = 1
	s.walked_out = 1
	s.turned_away = 2
	s.closed_out = 0
	s.no_dish = 0
	s.stuck = 0
	s.revenue = 1500.0
	var back: RestaurantStats = RestaurantStats.from_dict(s.to_dict())
	assert_eq(back.to_dict(), s.to_dict())
	assert_eq(back.revenue, 1500.0)
	assert_eq(back.turned_away, 2)


func test_a_restaurant_state_with_customers_round_trips() -> void:
	var r: RestaurantState = RestaurantState.new()
	r.map_id = NewGame.SHACK
	var g: CustomerGroup = _group(21)
	r.groups = [g]
	var t: Ticket = Ticket.new()
	t.id = 1
	t.dish = &"kappa_maki"
	t.group = 21
	t.member = 0
	t.tick = 100
	r.tickets = [t]
	r.next_ticket = 8
	var v: Review = Review.new()
	v.tick = 500
	v.day = 2
	v.segment = &"office"
	v.size = 1
	v.score = 90.0
	v.stars = 5
	v.dishes = [&"kappa_maki"]
	v.low = &"seat"
	r.reviews = [v]
	r.stats.arrived = 12
	r.stats.revenue = 1500.0
	r.stats.ate = 10
	r.stats.left_patience = 2
	r.sold_out = [&"salmon_nigiri"]
	r.stub_pass = {"minutes": 5.0, "quality": 0.8, "freshness": 90.0}
	r.arrival_minute = 725
	var data: Dictionary = r.to_dict()
	var back: RestaurantState = RestaurantState.from_dict(data)
	assert_eq(back.to_dict(), data, "the dicts are equal")
	assert_eq(back.groups.size(), 1)
	assert_eq(back.groups[0].members[0].dish, &"salmon_nigiri")
	assert_eq(back.tickets[0].id, 1)
	assert_eq(back.next_ticket, 8)
	assert_eq(back.reviews[0].low, &"seat")
	assert_eq(back.stats.revenue, 1500.0)
	assert_eq(back.sold_out, [&"salmon_nigiri"])
	var stub_minutes: float = back.stub_pass["minutes"]
	assert_eq(stub_minutes, 5.0)
	assert_eq(back.arrival_minute, 725)


func test_an_old_dict_without_customer_keys_loads_empty() -> void:
	var old: Dictionary = {
		"map": "shack", "name": "The old shack",
		"hours": [], "menu": [], "open": true,
	}
	var r: RestaurantState = RestaurantState.from_dict(old)
	assert_eq(r.groups.size(), 0)
	assert_eq(r.tickets.size(), 0)
	assert_eq(r.reviews.size(), 0)
	assert_eq(r.next_ticket, 1)
	assert_eq(r.arrival_minute, -1)
	assert_eq(r.sold_out.size(), 0)
	assert_eq(r.stub_pass, {})
	assert_eq(r.stats.revenue, 0.0)


func test_price_of_returns_the_base_price() -> void:
	var r: RestaurantState = RestaurantState.new()
	r.menu = [&"kappa_maki", &"salmon_nigiri"]
	var dish: DishDef = world.content.dish(r.menu[0])
	assert_not_null(dish)
	assert_eq(r.price_of(world, dish.id), dish.base_price)
	assert_eq(r.price_of(world, &"no_such_dish"), 0)
