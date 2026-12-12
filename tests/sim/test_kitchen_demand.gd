extends GutTest
## M1-11 step 4: the kitchen line's demand (open untaken tickets minus the
## unassigned plates on the pass) and sold-out dishes (a menu dish is sold out
## when an ingredient is not available on the map, one recipe level deep).

var world: SimWorld

func before_each() -> void:
	world = NewGame.create_world(5)
	world.step()   # the first tick registers the restaurants and the hatch

func _restaurant() -> RestaurantState:
	return RestaurantSystem.of(world).restaurant(NewGame.SHACK)

func _hatch() -> HatchState:
	return DockSystem.of(world).hatch_on(NewGame.SHACK)

func test_demand_is_open_tickets_minus_unassigned_pass_plates() -> void:
	var r: RestaurantState = _restaurant()
	for i: int in 3:
		var t: Ticket = Ticket.new()
		t.dish = &"salmon_nigiri"
		t.taken = i == 0
		r.tickets.append(t)
	var p: Plate = Plate.new()
	p.dish = &"salmon_nigiri"
	r.pass_plates.append(p)   # ticket == 0: nobody claimed it yet
	assert_eq(KitchenDemand.of(r), {&"salmon_nigiri": 1}, "3 tickets - 1 taken - 1 free plate = 1")

func test_demand_never_goes_below_zero_and_drops_zero_dishes() -> void:
	var r: RestaurantState = _restaurant()
	var t: Ticket = Ticket.new()
	t.dish = &"salmon_nigiri"
	r.tickets.append(t)
	for i: int in 2:
		var p: Plate = Plate.new()
		p.dish = &"salmon_nigiri"
		r.pass_plates.append(p)
	assert_eq(KitchenDemand.of(r), {}, "two free plates cover the one ticket, no dish left")

func test_kappa_maki_is_sold_out_without_cucumber_and_comes_back_with_the_event() -> void:
	var r: RestaurantState = _restaurant()
	assert_true(KitchenDemand.sold_out(world, r).has(&"kappa_maki"), "a fresh shack has no cucumber")
	var hatch: HatchState = _hatch()
	assert_not_null(hatch, "the shack starts with an import hatch")
	hatch.stock.add(ItemStack.of(&"cucumber", 10))
	hatch.stock.add(ItemStack.of(&"nori_sheet", 10))
	hatch.stock.add(ItemStack.of(&"shari", 10))
	var back: int = 0
	for i: int in world.content.balance().staff.scan_interval_ticks + 1:
		world.step()
		for e: SimEvent in world.events.of_type(KitchenDemand.EVENT_BACK):
			if DataRead.as_string_name(e.data.get("dish")) == &"kappa_maki":
				back += 1
	assert_false(r.sold_out.has(&"kappa_maki"), "the ingredients are on the map now")
	assert_gt(back, 0, "the dish_back event names kappa_maki")

func test_shari_is_available_one_recipe_level_deep_from_the_rice_cooker() -> void:
	var hatch: HatchState = _hatch()
	if hatch.stock.units(&"rice") == 0:
		hatch.stock.add(ItemStack.of(&"rice", 10))
	assert_false(KitchenDemand.available(world, NewGame.SHACK, &"shari"), "no shari and no rice vinegar")
	hatch.stock.add(ItemStack.of(&"rice_vinegar", 10))
	assert_true(KitchenDemand.available(world, NewGame.SHACK, &"shari"),
			"the rice cooker's recipe inputs (rice, rice vinegar) are on the map")
