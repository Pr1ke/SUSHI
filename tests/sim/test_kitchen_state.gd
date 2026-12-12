extends GutTest
## M1-11: the kitchen state classes (design §3): Plate with age_min and its
## round trip, RestaurantState's kitchen fields (pass plates, clean plates,
## dirty plates, ticket minutes, waste, alerts) saved and loaded, a Ticket's
## `taken` flag and a StaffMember carrying a Plate. Old dicts load as empty.

var world: SimWorld


func before_each() -> void:
	world = NewGame.create_world(5)


func _plate() -> Plate:
	var p: Plate = Plate.new()
	p.dish = &"salmon_nigiri"
	p.grade = 3
	p.freshness = 88.0
	p.quality = 0.94
	p.price_mult = 1.15
	p.made_tick = 1234
	p.ticket = 7
	p.stale = true
	p.age_min = 3.5
	return p


func test_plate_round_trip() -> void:
	var p: Plate = _plate()
	var q: Plate = Plate.from_dict(p.to_dict())
	assert_eq([q.dish, q.grade, q.ticket, int(q.stale)], [&"salmon_nigiri", 3, 7, 1])
	assert_eq(q.freshness, 88.0)
	assert_eq(q.quality, 0.94)
	assert_eq(q.price_mult, 1.15)
	assert_eq(q.made_tick, 1234)
	assert_eq(q.age_min, 3.5, "the pass age survives exactly")
	assert_eq(ExactFloat.decode(q.to_dict().get("age_min")), 3.5)


func test_plate_defaults() -> void:
	var p: Plate = Plate.new()
	assert_eq([p.dish, p.grade, p.freshness, p.quality, p.price_mult, p.made_tick, p.ticket, p.stale, p.age_min],
			[&"", 0, 0.0, 0.0, 0.0, 0, 0, false, 0.0])


func test_ticket_taken_is_saved() -> void:
	var t: Ticket = Ticket.new()
	t.dish = &"kappa_maki"
	t.id = 3
	t.taken = true
	var d: Dictionary = t.to_dict()
	assert_true(DataRead.as_bool(d.get("taken")))
	var back: Ticket = Ticket.from_dict(d)
	assert_true(back.taken)
	assert_false(Ticket.new().taken, "a fresh ticket is not taken")
	assert_false(Ticket.from_dict({"id": 1, "dish": "salmon_nigiri"}).taken, "old tickets load as not taken")


## A restaurant record for the test world's shack (peek registers nothing).
func _shack() -> RestaurantState:
	return RestaurantSystem.of(world).ensure(world, NewGame.SHACK)


func test_restaurant_kitchen_fields_round_trip() -> void:
	var r: RestaurantState = _shack()
	assert_not_null(r)
	r.pass_plates.append(_plate())
	r.clean_plates = 17
	r.dirty_at_seats[42] = 3
	r.dirty_at_wash = 5
	r.ticket_minutes.append(12.25)
	r.wasted["plates"] = 2
	r.wasted["shari"] = 10
	r.alerts.append(&"no_clean_plates")
	var d: Dictionary = r.to_dict()
	var back: RestaurantState = RestaurantState.from_dict(d)
	var via_json: Dictionary = JSON.parse_string(JSON.stringify(d))
	var back2: RestaurantState = RestaurantState.from_dict(via_json)
	assert_eq([back.pass_plates.size(), back2.pass_plates.size()], [1, 1], "the plate survives both round trips")
	assert_eq(back.pass_plates[0].dish, &"salmon_nigiri")
	assert_eq(back.pass_plates[0].age_min, 3.5)
	assert_eq(back.clean_plates, 17)
	assert_eq(back.dirty_at_seats, {42: 3}, "seat keys load as ints, not strings")
	assert_eq(back.dirty_at_wash, 5)
	assert_eq(back.ticket_minutes.size(), 1)
	assert_eq(back.ticket_minutes[0], 12.25)
	assert_eq(back.wasted, {"plates": 2, "shari": 10, "other": 0})
	assert_eq(back.alerts, [&"no_clean_plates"] as Array[StringName])
	# the same data survives a JSON round trip (what a save really does)
	assert_eq(back2.ticket_minutes, back.ticket_minutes, "exact through JSON too")
	# seat keys are saved as strings
	var seats: Dictionary = DataRead.as_dict(d.get("dirty_at_seats"))
	assert_eq(DataRead.as_int(seats.get("42")), 3)
	var wasted: Dictionary = DataRead.as_dict(d.get("wasted"))
	assert_eq(DataRead.as_int(wasted.get("plates")), 2)
	assert_eq(DataRead.as_int(wasted.get("shari")), 10)
	assert_eq(DataRead.as_int(wasted.get("other")), 0)


func test_ticket_minutes_keep_exact_values_and_the_cap() -> void:
	var r: RestaurantState = RestaurantSystem.peek(world, NewGame.SHACK)
	r.ticket_minutes.clear()
	for i: int in 200:
		r.ticket_minutes.append(float(i) / 3.0)
	var back: RestaurantState = RestaurantState.from_dict(r.to_dict())
	assert_eq(back.ticket_minutes, r.ticket_minutes, "200 exact floats survive the save")


func test_a_new_restaurant_starts_with_clean_plates() -> void:
	var r: RestaurantState = RestaurantSystem.peek(world, NewGame.SHACK)
	assert_eq(r.clean_plates, world.content.balance().kitchen.start_clean_plates)
	assert_eq(r.pass_plates.size(), 0)
	assert_eq(r.wasted[&"plates"], 0, "wasted starts at zero")
	assert_eq(r.alerts.size(), 0)


func test_old_dicts_load_as_empty() -> void:
	var old: Dictionary = {"map": "shack", "name": "Old", "menu": ["kappa_maki"], "next_ticket": 4, "hours": []}
	var r: RestaurantState = RestaurantState.from_dict(old)
	assert_eq(r.pass_plates.size(), 0)
	assert_eq(r.clean_plates, -1, "missing clean plates are marked for the system to fill in")
	assert_eq(r.dirty_at_seats.size(), 0)
	assert_eq(r.dirty_at_wash, 0)
	assert_eq(r.ticket_minutes.size(), 0)
	assert_eq(r.wasted[&"shari"], 0, "wasted loads as zero")
	assert_eq(r.alerts.size(), 0)
	# a saved dict with zeroed fields round-trips as empty too
	r.clean_plates = 0
	var back: RestaurantState = RestaurantState.from_dict(r.to_dict())
	assert_eq(back.clean_plates, 0, "an explicit 0 stays 0")


func test_staff_member_with_a_plate_round_trip() -> void:
	var m: StaffMember = StaffMember.new()
	m.id = 9
	m.map_id = NewGame.SHACK
	m.plate = _plate()
	var d: Dictionary = m.to_dict()
	assert_eq(DataRead.as_string_name(DataRead.as_dict(d.get("plate")).get("dish")), &"salmon_nigiri")
	var back: StaffMember = StaffMember.from_dict(d)
	assert_not_null(back.plate)
	assert_eq(back.plate.dish, &"salmon_nigiri")
	assert_eq(back.plate.age_min, 3.5)
	assert_eq(back.plate.ticket, 7)
	var empty: StaffMember = StaffMember.new()
	var back2: StaffMember = StaffMember.from_dict(empty.to_dict())
	assert_null(back2.plate, "no plate saves as null")
	var old: StaffMember = StaffMember.from_dict({"id": 1, "role": "porter"})
	assert_null(old.plate, "old dicts have no plate")


## An old save without clean_plates, loaded through the system: the first tick
## fills in the world's start count.
func test_an_old_save_gets_the_start_plates() -> void:
	world.step()
	var system: RestaurantSystem = RestaurantSystem.of(world)
	var data: Dictionary = system.save_state()
	for entry: Variant in DataRead.as_array(data.get("restaurants")):
		var restaurant: Dictionary = entry
		restaurant.erase("clean_plates")
	system.load_state(data)
	world.step()
	assert_eq(system.restaurant(NewGame.SHACK).clean_plates, world.content.balance().kitchen.start_clean_plates)
