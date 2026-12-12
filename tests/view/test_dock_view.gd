extends GutTest
## M1-17: DockView draws the farm's export dock with its real model (and no
## placeholder box), stacks the inbox crates on the deck and sends a crate
## flying into the chute on `crate_sent`. HatchView draws the crates of the
## shack's hatch stock and slides one out on `crate_arrived`.

var _view: DockView = null
var _hatch: HatchView = null


func before_each() -> void:
	_view = DockView.new()
	add_child(_view)
	_hatch = HatchView.new()
	add_child(_hatch)


func after_each() -> void:
	_view.free()
	_hatch.free()


## A new-game world: the farm with its export dock and the shack's interior.
func _world() -> SimWorld:
	return NewGame.create_world(5)


## The export dock structure of the farm.
func _dock(world: SimWorld) -> PlacedStructure:
	return world.map(NewGame.FARM).structures_of(&"export_dock")[0]


## Units of [param item] into the dock inbox, then one tick so the dock system
## has synced.
func _fill_inbox(world: SimWorld, item: StringName, qty: int) -> void:
	var dock: DockSystem = DockSystem.of(world)
	world.step()
	dock.docks()[0].inbox.add(ItemStack.of(item, qty))


## 1. The dock gets its model; StructurePlaceholders skips it.
func test_the_dock_gets_its_model_and_no_placeholder() -> void:
	var world: SimWorld = _world()
	_view.show_world(world)
	var dock: PlacedStructure = _dock(world)
	assert_eq(_view.model_count(), 1, "one model for the one dock")
	var model: Node3D = _view.model_of(dock.id)
	assert_not_null(model, "the dock model node")
	if model != null:
		assert_almost_eq(model.position.x, dock.origin.x + dock.size.x * 0.5, 0.001, "footprint centre")
		assert_almost_eq(model.position.z, dock.origin.y + dock.size.y * 0.5, 0.001)
		assert_almost_eq(model.rotation_degrees.y, 180.0, 0.001, "the model faces -Z, so it turns 180")
	assert_true(DockView.draws(&"export_dock"), "DockView draws docks")
	assert_false(DockView.draws(&"round_tank"), "and not tanks")
	var boxes: StructurePlaceholders = StructurePlaceholders.new()
	boxes.map_id = NewGame.FARM
	add_child(boxes)
	boxes.show_world(world)
	assert_null(boxes.get_node_or_null("export_dock_%d" % dock.id), "no box for the dock")
	assert_eq(boxes.get_node_or_null("shack_%d" % world.map(NewGame.FARM).structures_of(&"shack")[0].id) != null,
			true, "the shack still gets its box")
	boxes.free()


## 2. The inbox shows as deck crates, capped at six.
func test_inbox_crates_show_on_the_deck() -> void:
	var world: SimWorld = _world()
	_view.show_world(world)
	assert_eq(_view.crate_count(), 0, "an empty inbox shows nothing")
	_fill_inbox(world, &"rice", 35)
	_view.refresh_deck()
	assert_eq(_view.crate_count(), 4, "ceil(35 / 10) crates")
	_fill_inbox(world, &"salmon", int(world.content.balance().crate_units * 100.0))
	_view.refresh_deck()
	assert_eq(_view.crate_count(), DockView.DECK_CRATES, "capped at six crates")


## 3. `crate_sent` puts one crate in flight; it is gone after 0.8 s.
func test_crate_sent_spawns_a_flying_crate_that_goes_away() -> void:
	var world: SimWorld = _world()
	world.step()
	_view.show_world(world)
	var dock: DockState = DockSystem.of(world).docks()[0]
	var sent: SimEvent = SimEvent.new(DockSystem.EVENT_CRATE_SENT, dock.id,
			{"map": String(NewGame.FARM), "x": dock.origin.x, "y": dock.origin.y,
				"to_map": String(dock.link), "item": "rice", "qty": 10})
	_view.handle_events([sent])
	assert_eq(_view.flying_count(), 1, "one crate in flight")
	for i: int in 40:
		_view.update_flying(1.0 / 60.0)
	assert_eq(_view.flying_count(), 1, "still flying before 0.8 s")
	for i: int in 30:
		_view.update_flying(1.0 / 60.0)
	assert_eq(_view.flying_count(), 0, "gone after 0.8 s")
	var many: Array[SimEvent] = []
	for i: int in 12:
		many.append(SimEvent.new(DockSystem.EVENT_CRATE_SENT, dock.id, {"map": String(NewGame.FARM)}))
	_view.handle_events(many)
	assert_eq(_view.flying_count(), DockView.MAX_FLYING, "never more than eight in flight")


## 4. The shack's furniture draws the hatch and HatchView stacks its stock.
func test_the_hatch_shows_in_the_shack_and_stacks_its_stock() -> void:
	var world: SimWorld = _world()
	world.step()
	var hatch_structure: PlacedStructure = world.map(NewGame.SHACK).structures_of(&"import_hatch")[0]
	var furniture: InteriorFurniture = InteriorFurniture.new()
	add_child(furniture)
	furniture.build(world, NewGame.SHACK)
	var root: Node3D = furniture.get_node_or_null("import_hatch_%d" % hatch_structure.id)
	assert_not_null(root, "the hatch is a furniture piece of the shack")
	var models: int = 0
	if root != null:
		models += root.get_child_count()
	assert_eq(models, 1, "made of the kitchen_import_hatch model")
	var hatch: HatchState = DockSystem.of(world).hatch_on(NewGame.SHACK)
	assert_not_null(hatch, "the new game links the hatch")
	if hatch != null:
		hatch.stock.add(ItemStack.of(&"rice", 20))
		var arrived: SimEvent = SimEvent.new(&"crate_arrived", hatch.id,
				{"map": String(NewGame.SHACK), "x": hatch_structure.origin.x, "y": hatch_structure.origin.y,
					"from_map": String(NewGame.FARM), "item": "rice", "qty": 10})
		_hatch.build(world, NewGame.SHACK)
		assert_eq(_hatch.crate_count(), 2, "two crates of 20 units")
		_hatch.handle_events([arrived])
		assert_eq(_hatch.sliding_count(), 1, "one crate slides out of the hatch")
		for i: int in 60:
			_hatch.update_sliding(1.0 / 60.0)
		assert_eq(_hatch.sliding_count(), 0, "it lands after 0.6 s")


## 5. (review) The deck crates go away when the inbox empties: the old nodes
## past the new crate count must be freed, not left as children of the model.
func test_deck_crates_go_away_when_the_inbox_empties() -> void:
	var world: SimWorld = _world()
	_view.show_world(world)
	_fill_inbox(world, &"rice", 35)
	_view.refresh_deck()
	assert_eq(_view.crate_count(), 4, "35 rice makes four crates")
	var model: Node3D = _view.model_of(_dock(world).id)
	assert_not_null(model, "the dock model")
	if model == null:
		return
	assert_eq(_crate_children(model), 4, "four crate children hang on the model")
	DockSystem.of(world).docks()[0].inbox.take_all()
	_view.refresh_deck()
	assert_eq(_view.crate_count(), 0, "an empty inbox shows no crates")
	assert_eq(_crate_children(model), 0, "no crate children left on the model")


## The children of [param model] that are crate models (a "crate" mesh part).
func _crate_children(model: Node3D) -> int:
	var n: int = 0
	for c: Node in model.get_children():
		if c.find_child("crate", false, false) != null:
			n += 1
	return n


## 6. (review) A sliding crate is in the tree and survives the stock events of
## later ticks until its slide ends.
func test_a_crate_arrival_slides_a_crate_that_stays_through_stock_events() -> void:
	var world: SimWorld = _world()
	world.step()
	_hatch.build(world, NewGame.SHACK)
	var hatch: HatchState = DockSystem.of(world).hatch_on(NewGame.SHACK)
	assert_not_null(hatch, "the shack has a hatch")
	if hatch == null:
		return
	var arrived: SimEvent = SimEvent.new(&"crate_arrived", hatch.id,
			{"map": String(NewGame.SHACK), "item": "rice", "qty": 10})
	_hatch.handle_events([arrived])
	assert_eq(_hatch.sliding_count(), 1, "one crate slides out")
	var node: Node3D = _hatch.slide_at(0)
	assert_not_null(node, "the sliding crate is reachable")
	if node != null:
		assert_true(node.is_inside_tree(), "the sliding crate is in the tree")
	var put: SimEvent = SimEvent.new(Inventory.EVENT_PUT, hatch.id,
			{"map": String(NewGame.SHACK), "item": "rice", "qty": 10})
	_hatch.handle_events([put])
	assert_eq(_hatch.sliding_count(), 1, "a stock event keeps the sliding crate")
	for i: int in 42:
		_hatch.update_sliding(1.0 / 60.0)
	assert_eq(_hatch.sliding_count(), 0, "it lands after 0.7 s")


## 7. (review) The view sits on the hatch's origin, so STOCK_SLOTS and the slide
## land on the output tiles.
func test_the_view_is_placed_at_the_hatch_origin() -> void:
	var world: SimWorld = _world()
	world.step()
	var structure: PlacedStructure = world.map(NewGame.SHACK).structures_of(&"import_hatch")[0]
	assert_eq(structure.origin, Vector2i(2, 0), "the shack hatch is at (2, 0)")
	_hatch.build(world, NewGame.SHACK)
	assert_eq(_hatch.position, Vector3(2.0, 0.0, 0.0), "the crates hang from the hatch origin")
