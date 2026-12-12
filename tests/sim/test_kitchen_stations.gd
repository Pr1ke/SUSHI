extends GutTest
## M1-11 step 2: the kitchen stations make the dishes in demand. The dish of a
## station comes from the line's demand ([KitchenDemand.of] minus the COOK jobs
## on the board), its inputs, the clean plates and the pass room; the rice
## cooker only cooks when shari runs low and opening is near.

var world: SimWorld


func before_each() -> void:
	world = NewGame.create_world(5)
	world.step()   # the first tick registers the restaurants and the hatch


func _restaurant() -> RestaurantState:
	return RestaurantSystem.of(world).restaurant(NewGame.SHACK)


func _station(def_id: StringName) -> MachineState:
	var structures: Array[PlacedStructure] = world.map(NewGame.SHACK).structures_of(def_id)
	assert_gt(structures.size(), 0, "the shack starts with a %s" % String(def_id))
	return MachineSystem.of(world).machine(structures[0].id)


## One open ticket for [param dish] (the guest already ordered).
func _ticket(r: RestaurantState, dish: StringName) -> Ticket:
	var t: Ticket = Ticket.new()
	t.id = r.next_ticket
	r.next_ticket += 1
	t.dish = dish
	r.tickets.append(t)
	return t


## [param qty] fresh grade-B units of [param item] in the machine's input.
func _fill(m: MachineState, item: StringName, qty: int, freshness: float = 100.0) -> void:
	m.input.add(ItemStack.of(item, qty, 1, freshness))


func test_stations_pick_the_dish_with_the_highest_demand() -> void:
	var r: RestaurantState = _restaurant()
	r.clean_plates = 10
	_ticket(r, &"salmon_nigiri")
	_ticket(r, &"salmon_nigiri")
	_ticket(r, &"kappa_maki")
	var nigiri: MachineState = _station(&"nigiri_station")
	var maki: MachineState = _station(&"maki_station")
	_fill(nigiri, &"salmon_portion", 2)
	_fill(nigiri, &"shari", 2)
	_fill(maki, &"cucumber", 1)
	_fill(maki, &"nori_sheet", 1)
	_fill(maki, &"shari", 1)
	assert_eq(KitchenStations.pick_dish(world, r, nigiri), &"salmon_nigiri")
	assert_eq(KitchenStations.pick_dish(world, r, maki), &"kappa_maki")


func test_no_demand_means_no_recipe() -> void:
	var r: RestaurantState = _restaurant()
	r.clean_plates = 10
	var nigiri: MachineState = _station(&"nigiri_station")
	_fill(nigiri, &"salmon_portion", 2)
	_fill(nigiri, &"shari", 2)
	assert_eq(KitchenStations.pick_dish(world, r, nigiri), &"", "no ticket, no dish")
	assert_ne(MachineSystem.of(world).can_run_now(world, nigiri.id), "", "no dish, no run")


func test_no_clean_plates_means_no_dish() -> void:
	var r: RestaurantState = _restaurant()
	r.clean_plates = 0
	_ticket(r, &"salmon_nigiri")
	var nigiri: MachineState = _station(&"nigiri_station")
	_fill(nigiri, &"salmon_portion", 2)
	_fill(nigiri, &"shari", 2)
	assert_eq(KitchenStations.pick_dish(world, r, nigiri), &"", "no clean plate, no dish")


func test_full_pass_means_no_dish() -> void:
	var r: RestaurantState = _restaurant()
	r.clean_plates = 10
	var slots: int = world.content.balance().kitchen.pass_slots
	_ticket(r, &"salmon_nigiri")
	for i: int in slots:
		var p: Plate = Plate.new()
		p.dish = &"salmon_nigiri"
		p.ticket = 5   # assigned: it does not cancel the demand
		r.pass_plates.append(p)
	var nigiri: MachineState = _station(&"nigiri_station")
	_fill(nigiri, &"salmon_portion", 2)
	_fill(nigiri, &"shari", 2)
	assert_eq(KitchenStations.pick_dish(world, r, nigiri), &"", "the pass is full")


func test_stub_pass_stands_for_the_kitchen() -> void:
	var r: RestaurantState = _restaurant()
	r.clean_plates = 10
	r.stub_pass = {"minutes": 5.0}
	_ticket(r, &"salmon_nigiri")
	var nigiri: MachineState = _station(&"nigiri_station")
	_fill(nigiri, &"salmon_portion", 2)
	_fill(nigiri, &"shari", 2)
	assert_eq(KitchenStations.pick_dish(world, r, nigiri), &"", "the stub pass serves, the station does not cook")


func test_raw_dish_needs_fresh_ingredients() -> void:
	var r: RestaurantState = _restaurant()
	r.clean_plates = 10
	_ticket(r, &"salmon_nigiri")
	var nigiri: MachineState = _station(&"nigiri_station")
	_fill(nigiri, &"salmon_portion", 2, 30.0)   # below freshness_raw_min (40)
	_fill(nigiri, &"shari", 2)
	assert_eq(KitchenStations.pick_dish(world, r, nigiri), &"", "salmon at freshness 30 doesn't count")
	nigiri.input.take(&"salmon_portion", 2)
	_fill(nigiri, &"salmon_portion", 2, 45.0)
	assert_eq(KitchenStations.pick_dish(world, r, nigiri), &"salmon_nigiri", "fresh salmon counts")


func test_cook_job_carries_the_dish_and_covers_its_demand() -> void:
	var r: RestaurantState = _restaurant()
	r.clean_plates = 10
	_ticket(r, &"salmon_nigiri")
	var nigiri: MachineState = _station(&"nigiri_station")
	_fill(nigiri, &"salmon_portion", 2)
	_fill(nigiri, &"shari", 2)
	var tuning: StaffTuning = world.content.balance().staff
	var board: JobBoard = StaffSystem.of(world).board
	assert_gt(JobProducers.scan(world, board, tuning), 0, "the scan posts the cook job")
	var job: Job = null
	for j: Job in board.jobs():
		if j.kind == Job.COOK and j.target_id == nigiri.id:
			job = j
	assert_not_null(job, "the nigiri station has a COOK job")
	assert_eq(DataRead.as_string(job.payload.get("dish")), "salmon_nigiri")
	assert_eq(JobProducers.scan(world, board, tuning), 0, "the second scan posts nothing new")
	var second: int = 0
	for j: Job in board.jobs():
		if j.kind == Job.COOK and j.target_id == nigiri.id:
			second += 1
	assert_eq(second, 1, "one job per station")
	assert_eq(KitchenDemand.of(world, r), {}, "the job covers the ticket's demand")
	assert_eq(KitchenDemand.of(world, r, job.id), {&"salmon_nigiri": 1},
			"with the station's own job out, the demand is there")


func test_rice_cooker_wants_shari_only_when_low_and_opening_near() -> void:
	var cooker: MachineState = _station(&"rice_cooker")
	var hatch: HatchState = DockSystem.of(world).hatch_on(NewGame.SHACK)
	hatch.stock.add(ItemStack.of(&"shari", 20))
	assert_false(KitchenStations.wants_shari(world, cooker), "20 shari on the map is enough")
	hatch.stock.take(&"shari", 15)
	world.clock.skip_to_time_of_day(10, 30)   # the shack opens at 11:00
	assert_true(KitchenStations.wants_shari(world, cooker), "5 shari, opening within the prep lead")
	world.clock.skip_to_time_of_day(3, 0)
	assert_false(KitchenStations.wants_shari(world, cooker), "03:00 is far from opening")


## Only raw dishes need fresh ingredients: kappa maki (veg) takes cucumber at 30.
func test_a_cooked_or_veg_dish_takes_older_ingredients() -> void:
	var r: RestaurantState = _restaurant()
	var maki: MachineState = _station(&"maki_station")
	_ticket(r, &"kappa_maki")
	_fill(maki, &"cucumber", 1, 30.0)
	_fill(maki, &"nori_sheet", 1)
	_fill(maki, &"shari", 1)
	assert_eq(KitchenStations.pick_dish(world, r, maki), &"kappa_maki")


## An assembler's status follows its dishes (M1-11): no demand is IDLE (not a
## warning), demand without inputs is NO_INPUT, a dish it can make is IDLE until
## its cook job is posted, then NO_STAFF while nobody has reserved the job.
func test_station_status_follows_demand_and_inputs() -> void:
	var r: RestaurantState = _restaurant()
	var nigiri: MachineState = _station(&"nigiri_station")
	assert_eq(KitchenStations.status(world, nigiri), MachineState.IDLE, "no demand: idle, no warning")
	_ticket(r, &"salmon_nigiri")
	assert_eq(KitchenStations.status(world, nigiri), MachineState.NO_INPUT, "an order but no salmon")
	_fill(nigiri, &"salmon_portion", 1)
	_fill(nigiri, &"shari", 1)
	assert_eq(KitchenStations.status(world, nigiri), MachineState.IDLE, "makeable, no job yet")
	JobProducers.scan(world, StaffSystem.of(world).board, world.content.balance().staff)
	assert_not_null(KitchenStations.own_job(world, nigiri), "the cook job is posted")
	assert_eq(KitchenStations.status(world, nigiri), MachineState.NO_STAFF, "the job waits for a cook")
