extends GutTest
## M0-05: maps are part of the saved state (TECH §4.1, §8). A save round trip
## keeps every map (outdoor and interior), its terrain, plots and structures,
## and the state hash; worlds without maps save exactly as before.

var _root: String
var _store: SaveStore


func before_each() -> void:
	_root = SaveTestSupport.unique_root("maps")
	_store = SaveStore.new(_root)


func after_each() -> void:
	SaveTestSupport.remove_root(_root)


func _save_and_load(world: SimWorld, slot: String) -> SimWorld:
	var meta: Dictionary = SaveFormat.build_meta(world, slot, "manual", 1000.0, 0.0, "test")
	assert_eq(_store.write(slot, SaveDocument.from_world(world), meta), OK, _store.last_error)
	var loaded: SimWorld = _store.load_world(slot)
	assert_not_null(loaded, _store.last_error)
	return loaded


## A world with two small maps: an outdoor farm and an interior room.
func _two_map_world() -> SimWorld:
	var world: SimWorld = GridTestSupport.small_world(null, 11)
	WalletSystem.of(world).coins = 50000
	var room: WorldGrid = WorldGrid.new(&"shack", Vector2i(8, 6), WorldGrid.KIND_INTERIOR, 0, WorldGrid.Terrain.FLOOR)
	for x: int in 8:
		room.set_terrain(x, 0, WorldGrid.Terrain.WALL)
	world.add_map(room)
	world.commands.push(PlaceStructureCommand.new(GridTestSupport.MAP, &"round_tank", Vector2i(4, 3), 1))
	world.commands.push(PaintAreaCommand.new(GridTestSupport.MAP, &"field_plot", Rect2i(4, 0, 2, 2)))
	world.commands.push(PlaceStructureCommand.new(GridTestSupport.MAP, &"pipe", Vector2i(4, 1)))
	world.commands.push(BuyLandPlotCommand.new(GridTestSupport.MAP, Vector2i(1, 0)))
	world.commands.push(PlaceStructureCommand.new(&"shack", &"fillet_station", Vector2i(2, 2), 1))
	world.step()
	assert_eq(world.events.of_type(CommandSystem.EVENT_REJECTED).size(), 0, "every command applied")
	return world


func test_two_maps_round_trip() -> void:
	var world: SimWorld = _two_map_world()
	var loaded: SimWorld = _save_and_load(world, "two_maps")
	assert_eq(loaded.state_hash(), world.state_hash())
	assert_eq(loaded.map_ids(), [&"shack", &"test"] as Array[StringName])
	var room: WorldGrid = loaded.map(&"shack")
	assert_eq(room.kind, WorldGrid.KIND_INTERIOR)
	assert_eq(room.terrain_at(3, 0), WorldGrid.Terrain.WALL)
	assert_eq(room.terrain_at(3, 3), WorldGrid.Terrain.FLOOR)
	assert_ne(room.occupant(WorldGrid.Layer.BUILDING, 2, 3), EntityStore.NONE, "the turned station covers (2, 3)")
	var farm: WorldGrid = loaded.map(GridTestSupport.MAP)
	assert_true(farm.is_plot_owned(Vector2i(1, 0)), "the bought plot")
	assert_eq(farm.structure_count(), 3)
	assert_ne(farm.occupant(WorldGrid.Layer.GROUND, 4, 1), EntityStore.NONE)
	assert_ne(farm.occupant(WorldGrid.Layer.PIPE, 4, 1), EntityStore.NONE)
	assert_eq(WalletSystem.balance(loaded), WalletSystem.balance(world))


func test_the_future_is_the_same_after_loading() -> void:
	var world: SimWorld = _two_map_world()
	var loaded: SimWorld = _save_and_load(world, "future")
	for w: SimWorld in [world, loaded]:
		var tank: int = w.map(GridTestSupport.MAP).structures_of(&"round_tank")[0].id
		w.commands.push(RemoveStructureCommand.new(GridTestSupport.MAP, tank))
		w.commands.push(PlaceStructureCommand.new(GridTestSupport.MAP, &"round_tank", Vector2i(9, 0)))
		w.commands.push(PlaceStructureCommand.new(&"shack", &"fillet_station", Vector2i(5, 3)))
		for i: int in 50:
			w.step()
	assert_eq(loaded.entities.peek_next_id(), world.entities.peek_next_id(), "ids continue from the same point")
	assert_eq(loaded.state_hash(), world.state_hash())


func test_a_new_game_round_trips() -> void:
	var world: SimWorld = NewGame.create_world(42)
	var loaded: SimWorld = _save_and_load(world, "new_game")
	assert_eq(loaded.state_hash(), world.state_hash())
	assert_eq(loaded.map(NewGame.FARM).structure_count(), world.map(NewGame.FARM).structure_count())


func test_worlds_without_maps_save_as_before() -> void:
	var bare: SimWorld = SimWorld.new(3)
	assert_false(bare.to_dict().has("maps"), "no maps key, so old saves keep their hash")
	var with_map: SimWorld = SimWorld.new(3)
	with_map.add_map(WorldGrid.new(&"m", Vector2i(4, 4)))
	assert_true(with_map.to_dict().has("maps"))
	assert_ne(with_map.state_hash(), bare.state_hash(), "maps are hashed")
	var copy: SimWorld = SimWorld.new(0)
	copy.load_dict(DataRead.as_dict(JSON.parse_string(JSON.stringify(with_map.to_dict()))))
	assert_eq(copy.state_hash(), with_map.state_hash())
