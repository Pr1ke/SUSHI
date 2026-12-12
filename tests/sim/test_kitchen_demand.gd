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

## A world with some stock on the shack and one rice cooker, so the
## recipe-level rule has a machine to look at.
func _stocked_world() -> SimWorld:
	var w: SimWorld = NewGame.create_world(5)
	w.step()
	var hatch: HatchState = DockSystem.of(w).hatch_on(NewGame.SHACK)
	hatch.stock.add(ItemStack.of(&"rice", 10))
	w.step()
	var shack: WorldGrid = w.map(NewGame.SHACK)
	var free_cell: Vector2i = Vector2i(6, 6)
	for y: int in range(4, 8):
		for x: int in range(4, 8):
			if shack.terrain_at(x, y) == WorldGrid.Terrain.FLOOR and shack.occupant(WorldGrid.Layer.BUILDING, x, y) == 0:
				free_cell = Vector2i(x, y)
	assert_eq(GridTestSupport.run(w, PlaceStructureCommand.new(NewGame.SHACK, &"rice_cooker",
			free_cell)), "", "the rice cooker stands in the shack")
	return w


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
	assert_eq(KitchenDemand.of(world, r), {&"salmon_nigiri": 1}, "3 tickets - 1 taken - 1 free plate = 1")


func test_demand_never_goes_below_zero_and_drops_zero_dishes() -> void:
	var r: RestaurantState = _restaurant()
	var t: Ticket = Ticket.new()
	t.dish = &"salmon_nigiri"
	r.tickets.append(t)
	for i: int in 2:
		var p: Plate = Plate.new()
		p.dish = &"salmon_nigiri"
		r.pass_plates.append(p)
	assert_eq(KitchenDemand.of(world, r), {}, "two free plates cover the one ticket, no dish left")


func test_kappa_maki_is_sold_out_without_cucumber_and_comes_back_with_the_event() -> void:
	world = _stocked_world()
	var r: RestaurantState = _restaurant()
	var hatch: HatchState = _hatch()
	var interval: int = world.content.balance().staff.scan_interval_ticks
	for i: int in interval + 1:
		world.step()
	assert_true(r.sold_out.has(&"kappa_maki"), "no cucumber on the map: the menu holds it sold out")
	hatch.stock.add(ItemStack.of(&"cucumber", 10))
	hatch.stock.add(ItemStack.of(&"nori_sheet", 10))
	hatch.stock.add(ItemStack.of(&"shari", 10))
	var back: int = 0
	for i: int in interval + 1:
		world.step()
		for e: SimEvent in world.events.of_type(KitchenDemand.EVENT_BACK):
			if DataRead.as_string_name(e.data.get("dish")) == &"kappa_maki":
				back += 1
	assert_false(r.sold_out.has(&"kappa_maki"), "the ingredients are on the map now")
	assert_gt(back, 0, "the dish_back event names kappa_maki")
	# ... and out again when the cucumber leaves the map
	Inventory.take(world, hatch.stock, &"cucumber", 10)
	var out: int = 0
	for i: int in interval + 1:
		world.step()
		for e: SimEvent in world.events.of_type(KitchenDemand.EVENT_SOLD_OUT):
			if DataRead.as_string_name(e.data.get("dish")) == &"kappa_maki":
				out += 1
	assert_true(r.sold_out.has(&"kappa_maki"), "sold out again")
	assert_gt(out, 0, "the dish_sold_out event names kappa_maki")


func test_shari_is_available_one_recipe_level_deep_from_the_rice_cooker() -> void:
	world = _stocked_world()
	var hatch: HatchState = _hatch()
	assert_eq(hatch.stock.units(&"shari"), 0, "no shari on the map yet")
	assert_eq(hatch.stock.units(&"rice_vinegar"), 0, "no rice vinegar yet either")
	assert_false(KitchenDemand.available(world, NewGame.SHACK, &"shari"), "the inputs are not all there")
	hatch.stock.add(ItemStack.of(&"rice_vinegar", 10))
	assert_true(KitchenDemand.available(world, NewGame.SHACK, &"shari"),
			"the rice cooker's recipe inputs (rice, rice vinegar) are on the map")
