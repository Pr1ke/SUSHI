extends GutTest
## M0-05 acceptance: PlaceStructure, RemoveStructure, PaintArea and BuyLandPlot
## validate terrain, layers, ownership and cost, through real ticks. The map is
## GridTestSupport's 16 x 16 test map (shallow x 0-1, sand x 2-3, rock (5, 2),
## road row y 7 at x 4-7, only plot (0, 0) = tiles 0-7 owned).

const MAP: StringName = GridTestSupport.MAP

var world: SimWorld
var grid: WorldGrid


func before_each() -> void:
	world = GridTestSupport.small_world()
	grid = world.map(MAP)


func _place(def: StringName, at: Vector2i, rotation: int = 0) -> String:
	return GridTestSupport.run(world, PlaceStructureCommand.new(MAP, def, at, rotation))


func _paint(def: StringName, rect: Rect2i) -> String:
	return GridTestSupport.run(world, PaintAreaCommand.new(MAP, def, rect))


func _occupant(layer: int, x: int, y: int) -> int:
	return grid.occupant(layer, x, y)


# --- terrain ----------------------------------------------------------------------

func test_placing_on_invalid_terrain_is_rejected() -> void:
	assert_eq(_place(&"round_tank", Vector2i(1, 0)), "Round tank can't be built on shallow")
	assert_eq(_place(&"round_tank", Vector2i(4, 1)), "Round tank can't be built on rock")
	assert_eq(_place(&"round_tank", Vector2i(4, 5)), "Round tank can't be built on road")
	assert_eq(_place(&"sea_intake", Vector2i(4, 0)), "Sea intake can't be built on land")
	assert_eq(grid.structure_count(), 0, "nothing was built")
	assert_eq(WalletSystem.balance(world), GridTestSupport.COINS, "nothing was paid")


func test_valid_terrain_is_accepted() -> void:
	assert_eq(_place(&"round_tank", Vector2i(2, 0)), "", "sand and land")
	assert_eq(_place(&"sea_intake", Vector2i(1, 4)), "", "the sea intake stands in the shallows")
	assert_eq(_place(&"pipe", Vector2i(6, 7)), "", "pipes may cross the road")
	assert_eq(_paint(&"field_plot", Rect2i(2, 4, 2, 1)), "Field can't be built on sand", "fields need land")


# --- layers -------------------------------------------------------------------------

func test_overlaps_on_the_same_layer_are_rejected() -> void:
	assert_eq(_place(&"round_tank", Vector2i(4, 3)), "")
	assert_eq(_place(&"round_tank", Vector2i(5, 4)), "Blocked by Round tank")
	assert_eq(_place(&"well_pump", Vector2i(6, 5)), "Blocked by Round tank")
	assert_eq(_place(&"pipe", Vector2i(7, 0)), "")
	assert_eq(_place(&"pipe", Vector2i(7, 0)), "Blocked by Pipe", "one pipe per tile")
	assert_eq(_paint(&"field_plot", Rect2i(4, 0, 2, 2)), "")
	assert_eq(_paint(&"paddy_plot", Rect2i(5, 1, 1, 1)), "Blocked by Field", "plots share the ground layer")


func test_layers_stack_only_when_both_definitions_allow_it() -> void:
	assert_eq(_paint(&"field_plot", Rect2i(4, 0, 2, 2)), "")
	assert_eq(_place(&"pipe", Vector2i(4, 0)), "", "a pipe runs under a field (both allow it)")
	assert_ne(_occupant(WorldGrid.Layer.GROUND, 4, 0), EntityStore.NONE)
	assert_ne(_occupant(WorldGrid.Layer.PIPE, 4, 0), EntityStore.NONE)
	assert_eq(_place(&"well_pump", Vector2i(5, 1)), "Blocked by Field", "a building can't stand on a field")
	assert_eq(_place(&"round_tank", Vector2i(4, 3)), "")
	assert_eq(_place(&"pipe", Vector2i(5, 4)), "Blocked by Round tank", "the tank doesn't let pipes under it")


func test_one_sided_stacking_is_not_enough() -> void:
	var extra: Array[Dictionary] = [
		{"id": "pipe_rack", "name": "Pipe rack", "kind": "storage", "storage": "ambient", "capacity": 4, "category": "farm",
				"stacks_with": ["pipe"], "cost": 10, "unlock": "start"},
		{"id": "deep_pipe", "name": "Deep pipe", "kind": "pipe", "category": "water",
				"stacks_with": ["building"], "cost": 20, "unlock": "start"},
	]
	var content: ContentDB = GridTestSupport.content_with_buildings(extra)
	assert_true(content.is_valid(), "\n".join(content.error_lines()))
	world = GridTestSupport.small_world(content)
	grid = world.map(MAP)
	assert_eq(_place(&"pipe", Vector2i(4, 0)), "")
	assert_eq(_place(&"pipe_rack", Vector2i(4, 0)), "Blocked by Pipe", "the plain pipe doesn't allow a building")
	assert_eq(_place(&"deep_pipe", Vector2i(6, 0)), "")
	assert_eq(_place(&"pipe_rack", Vector2i(6, 0)), "", "both sides allow it")
	assert_eq(grid.occupant(WorldGrid.Layer.BUILDING, 6, 0), world.map(MAP).structures_of(&"pipe_rack")[0].id)


# --- rotation -------------------------------------------------------------------------

func test_rotation_changes_the_footprint() -> void:
	var cmd: PlaceStructureCommand = PlaceStructureCommand.new(MAP, &"fillet_station", Vector2i(4, 0), 0)
	assert_eq(GridTestSupport.run(world, cmd), "")
	var flat: PlacedStructure = grid.structure(cmd.placed_id)
	assert_eq(flat.rect(), Rect2i(4, 0, 2, 1), "2 x 1 unrotated")
	assert_eq(_occupant(WorldGrid.Layer.BUILDING, 5, 0), flat.id)
	assert_eq(_occupant(WorldGrid.Layer.BUILDING, 4, 1), EntityStore.NONE)

	cmd = PlaceStructureCommand.new(MAP, &"fillet_station", Vector2i(7, 0), 1)
	assert_eq(GridTestSupport.run(world, cmd), "")
	var turned: PlacedStructure = grid.structure(cmd.placed_id)
	assert_eq(turned.rect(), Rect2i(7, 0, 1, 2), "a quarter turn makes it 1 x 2")
	assert_eq(turned.rotation, 1)
	assert_eq(_occupant(WorldGrid.Layer.BUILDING, 7, 1), turned.id)
	assert_eq(_occupant(WorldGrid.Layer.BUILDING, 8, 0), EntityStore.NONE)


func test_rotation_decides_whether_it_fits() -> void:
	assert_eq(_place(&"fillet_station", Vector2i(7, 3), 0), "You don't own this land", "x 7-8 crosses into plot (1, 0)")
	assert_eq(_place(&"fillet_station", Vector2i(7, 3), 2), "You don't own this land", "half turns keep the size")
	assert_eq(_place(&"fillet_station", Vector2i(7, 3), 3), "", "turned, it fits on x 7")
	assert_eq(_place(&"fillet_station", Vector2i(6, 3), 4), "Invalid rotation 4")


# --- removal -------------------------------------------------------------------------

func test_removing_a_structure_frees_its_tiles() -> void:
	var cmd: PlaceStructureCommand = PlaceStructureCommand.new(MAP, &"round_tank", Vector2i(4, 3))
	assert_eq(GridTestSupport.run(world, cmd), "")
	var id: int = cmd.placed_id
	assert_eq(world.entities.kind_of(id), &"round_tank", "the entity kind is the definition id")
	assert_eq(GridTestSupport.run(world, RemoveStructureCommand.new(MAP, id)), "")
	for y: int in range(3, 6):
		for x: int in range(4, 7):
			assert_eq(_occupant(WorldGrid.Layer.BUILDING, x, y), EntityStore.NONE, "tile %d,%d is free" % [x, y])
	assert_false(grid.has_structure(id))
	assert_false(world.entities.exists(id))
	assert_eq(world.events.of_type(&"structure_removed").size(), 1)
	assert_eq(_place(&"well_pump", Vector2i(5, 4)), "", "the freed tiles can be built on again")


func test_removing_an_area_keeps_the_pipe_under_it() -> void:
	var paint: PaintAreaCommand = PaintAreaCommand.new(MAP, &"field_plot", Rect2i(4, 0, 2, 2))
	assert_eq(GridTestSupport.run(world, paint), "")
	assert_eq(_place(&"pipe", Vector2i(4, 1)), "")
	assert_eq(GridTestSupport.run(world, RemoveStructureCommand.new(MAP, paint.placed_id)), "")
	assert_eq(_occupant(WorldGrid.Layer.GROUND, 4, 1), EntityStore.NONE)
	assert_ne(_occupant(WorldGrid.Layer.PIPE, 4, 1), EntityStore.NONE, "only the field's layer was cleared")


func test_removal_rejections() -> void:
	assert_eq(GridTestSupport.run(world, RemoveStructureCommand.new(MAP, 999)), "Nothing to remove")
	assert_eq(GridTestSupport.run(world, RemoveStructureCommand.new(&"nowhere", 1)), "Unknown map \"nowhere\"")
	var facade: PlacedStructure = PlacedStructure.new()
	facade.id = world.entities.create(&"shack")
	facade.def_id = &"shack"
	facade.origin = Vector2i(4, 3)
	facade.size = Vector2i(2, 2)
	facade.interior_map_id = &"shack"
	grid.add_structure(facade)
	assert_eq(GridTestSupport.run(world, RemoveStructureCommand.new(MAP, facade.id)), "A restaurant can't be removed")


# --- ownership ---------------------------------------------------------------------

func test_an_unowned_plot_is_rejected() -> void:
	assert_eq(_place(&"round_tank", Vector2i(9, 0)), "You don't own this land")
	assert_eq(_place(&"round_tank", Vector2i(6, 0)), "You don't own this land", "straddling the plot edge")
	assert_eq(_paint(&"field_plot", Rect2i(6, 0, 4, 2)), "You don't own this land")
	assert_eq(_place(&"pipe", Vector2i(16, 0)), "Outside the map")


func test_buying_the_next_plot_opens_it() -> void:
	WalletSystem.of(world).coins = 20000
	assert_eq(GridTestSupport.run(world, BuyLandPlotCommand.new(MAP, Vector2i(1, 0))), "")
	assert_true(grid.is_plot_owned(Vector2i(1, 0)))
	assert_eq(world.events.of_type(&"land_plot_bought").size(), 1)
	assert_eq(_place(&"round_tank", Vector2i(9, 0)), "")
	assert_eq(_place(&"round_tank", Vector2i(6, 3)), "", "now it may straddle the two plots")


func test_land_plot_rules() -> void:
	assert_eq(GridTestSupport.run(world, BuyLandPlotCommand.new(MAP, Vector2i(1, 1))),
			"Only land next to yours is for sale", "diagonal is not next to it")
	assert_eq(GridTestSupport.run(world, BuyLandPlotCommand.new(MAP, Vector2i(0, 0))), "You already own this land")
	assert_eq(GridTestSupport.run(world, BuyLandPlotCommand.new(MAP, Vector2i(2, 0))), "Outside the map")
	world.add_map(WorldGrid.new(&"inside", Vector2i(8, 6), WorldGrid.KIND_INTERIOR, 0, WorldGrid.Terrain.FLOOR))
	assert_eq(GridTestSupport.run(world, BuyLandPlotCommand.new(&"inside", Vector2i(0, 0))),
			"This map has no land plots")
	assert_eq(WalletSystem.balance(world), GridTestSupport.COINS)


# --- cost ------------------------------------------------------------------------------

func test_the_cost_is_deducted() -> void:
	assert_eq(_place(&"round_tank", Vector2i(4, 3)), "")
	assert_eq(WalletSystem.balance(world), GridTestSupport.COINS - 4000, "CONTENT 4: a round tank costs 4,000")
	var changes: Array[SimEvent] = world.events.of_type(WalletSystem.EVENT_COINS_CHANGED)
	assert_eq(changes.size(), 1)
	var delta: int = DataRead.as_int(changes[0].data.get("delta"))
	assert_eq(delta, -4000)
	assert_eq(_place(&"pipe", Vector2i(7, 0)), "")
	assert_eq(WalletSystem.balance(world), GridTestSupport.COINS - 4020, "pipes cost 20 per tile")
	assert_eq(GridTestSupport.run(world, BuyLandPlotCommand.new(MAP, Vector2i(0, 1))), "")
	assert_eq(WalletSystem.balance(world), GridTestSupport.COINS - 9020, "a land plot costs balance.land_plot_price")


func test_painting_costs_per_tile() -> void:
	var extra: Array[Dictionary] = [
		{"id": "herb_box", "name": "Herb box", "kind": "plot", "plot_type": "herb_box", "category": "farm", "terrain": ["land"],
				"cost": 3, "unlock": "start"},
	]
	world = GridTestSupport.small_world(GridTestSupport.content_with_buildings(extra))
	assert_eq(GridTestSupport.run(world, PaintAreaCommand.new(MAP, &"herb_box", Rect2i(4, 3, 3, 2))), "")
	assert_eq(WalletSystem.balance(world), GridTestSupport.COINS - 18, "3 coins x 6 tiles")
	assert_eq(_paint(&"field_plot", Rect2i(4, 0, 1, 1)), "")
	assert_eq(WalletSystem.balance(world), GridTestSupport.COINS - 18, "fields are free for now")


func test_too_few_coins_is_rejected_and_changes_nothing() -> void:
	var limit: int = WalletSystem.credit_limit(world)
	WalletSystem.of(world).coins = 3999 - limit
	assert_eq(_place(&"round_tank", Vector2i(4, 3)), "The Co-op's credit limit stops this purchase (needs 4000, you can borrow 3999 more)")
	assert_eq(grid.structure_count(), 0)
	assert_eq(world.entities.count(), 0, "no entity was allocated")
	assert_eq(WalletSystem.balance(world), 3999 - limit)
	WalletSystem.of(world).coins = 4999 - limit
	assert_eq(GridTestSupport.run(world, BuyLandPlotCommand.new(MAP, Vector2i(1, 0))),
			"The Co-op's credit limit stops this purchase (needs 5000, you can borrow 4999 more)")


# --- definitions ------------------------------------------------------------------------

func test_only_known_buildable_definitions_are_placed() -> void:
	assert_eq(_place(&"shack", Vector2i(4, 3)), "Old shack is not for sale")
	assert_eq(_place(&"counter", Vector2i(4, 3)), "Sushi counter is not for sale")
	assert_eq(_place(&"spaceship", Vector2i(4, 3)), "Unknown building \"spaceship\"")
	assert_eq(_place(&"field_plot", Vector2i(4, 3)), "Field is painted as an area")
	assert_eq(_paint(&"round_tank", Rect2i(4, 3, 3, 3)), "Round tank can't be painted")
	assert_eq(_paint(&"field_plot", Rect2i(4, 3, 0, 2)), "The area is empty")
	assert_eq(GridTestSupport.run(world, PlaceStructureCommand.new(&"moon", &"pipe", Vector2i.ZERO)),
			"Unknown map \"moon\"")


# --- command logs ------------------------------------------------------------------------

func test_commands_survive_a_log_round_trip() -> void:
	var commands: Array[SimCommand] = [
		PlaceStructureCommand.new(MAP, &"round_tank", Vector2i(4, 3), 3),
		RemoveStructureCommand.new(MAP, 12),
		PaintAreaCommand.new(MAP, &"paddy_plot", Rect2i(1, 2, 3, 4)),
		BuyLandPlotCommand.new(MAP, Vector2i(1, 0)),
	]
	for cmd: SimCommand in commands:
		var text: String = JSON.stringify(cmd.to_dict())
		var back: SimCommand = SimCommand.from_dict(DataRead.as_dict(JSON.parse_string(text)))
		assert_not_null(back, text)
		assert_eq(back.to_dict(), cmd.to_dict(), "%s round trips" % cmd.type_id())
