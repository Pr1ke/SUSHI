extends GutTest
## M0-05 acceptance: the starting map from data/map.json is the same every time
## and holds the CONTENT §13 start (owned 64 x 64 with coast, a 6 x 6 field, a
## well pump, an empty round tank piped toward an unbuilt sea intake, the
## shack facade linked to its interior map) in the GDD §7 zones. The shack's
## interior map itself is covered by test_interior_map.gd (M1-09).

var world: SimWorld
var farm: WorldGrid


func before_all() -> void:
	world = NewGame.create_world(20261206)
	farm = world.map(NewGame.FARM)


func test_the_farm_map_exists_with_its_plots() -> void:
	assert_not_null(farm)
	assert_eq(world.map_ids(), [&"farm", &"shack"] as Array[StringName], "a new game creates the farm and the shack interior (M1-09)")
	assert_eq(farm.kind, WorldGrid.KIND_OUTDOOR)
	assert_eq(farm.size, Vector2i(256, 256), "GDD 7.1")
	assert_eq(farm.plot_size, 32)
	var owned: Array[Vector2i] = farm.owned_plots()
	assert_eq(owned.size(), 4, "2 x 2 plots = 64 x 64 tiles")
	var area: Rect2i = farm.plot_rect(owned[0])
	for plot: Vector2i in owned:
		area = area.merge(farm.plot_rect(plot))
	assert_eq(area, Rect2i(32, 96, 64, 64), "one 64 x 64 block")


func test_the_same_map_every_time() -> void:
	var again: SimWorld = NewGame.create_world(20261206)
	assert_eq(again.state_hash(), world.state_hash(), "same seed, same world")
	var other_seed: WorldGrid = NewGame.create_world(5).map(NewGame.FARM)
	assert_eq(Canonical.to_text(other_seed.to_dict()), Canonical.to_text(farm.to_dict()),
			"the map is hand-authored: the seed doesn't change it")


func test_the_starting_layout_is_valid() -> void:
	var fresh: SimWorld = SimWorld.create_default(1)
	var problems: PackedStringArray = NewGame.build_map(fresh, fresh.content.map_def(NewGame.FARM))
	assert_eq(problems, PackedStringArray(), "every starting structure passes the placement checks")
	for s: PlacedStructure in farm.structures():
		for y: int in range(s.origin.y, s.origin.y + s.size.y):
			for x: int in range(s.origin.x, s.origin.x + s.size.x):
				assert_true(farm.is_tile_owned(x, y), "%s %d stands on owned land" % [s.def_id, s.id])
		assert_eq(world.entities.kind_of(s.id), s.def_id)


func test_it_includes_the_starting_structures() -> void:
	assert_eq(farm.structures_of(&"round_tank").size(), 1, "1 empty round tank")
	assert_eq(farm.structures_of(&"well_pump").size(), 1, "a well pump")
	assert_eq(farm.structures_of(&"sea_intake").size(), 0, "the sea intake is not built yet")
	var fields: Array[PlacedStructure] = farm.structures_of(&"field_plot")
	assert_eq(fields.size(), 1)
	assert_eq(fields[0].size, Vector2i(6, 6), "a 6 x 6 field")
	assert_eq(fields[0].layer, WorldGrid.Layer.GROUND)
	var shacks: Array[PlacedStructure] = farm.structures_of(&"shack")
	assert_eq(shacks.size(), 1, "the shack facade")
	assert_eq(shacks[0].interior_map_id, &"shack", "linked to its interior map (M1-09)")
	assert_eq(world.entities.count(), farm.structure_count() + world.map(NewGame.SHACK).structure_count() + 1,
			"one entity per structure, plus the Owner (M1-06)")
	assert_eq(WalletSystem.balance(world), 20000, "CONTENT 1: 20,000 coins")


func test_the_tank_is_piped_to_the_beach() -> void:
	var tank: PlacedStructure = farm.structures_of(&"round_tank")[0]
	var pipes: Array[PlacedStructure] = farm.structures_of(&"pipe")
	assert_eq(pipes.size(), 6, "a short pipe")
	var tiles: Dictionary[Vector2i, bool] = {}
	for p: PlacedStructure in pipes:
		tiles[p.origin] = true
	# The pipe is one straight run from the tank's west side to the shore.
	var y: int = tank.origin.y + 1
	var x: int = tank.origin.x - 1
	var run: int = 0
	while tiles.has(Vector2i(x, y)):
		run += 1
		x -= 1
	assert_eq(run, 6, "every pipe tile is in the run")
	assert_eq(farm.terrain_at(x, y), WorldGrid.Terrain.SHALLOW, "it ends at the shallows: the sea intake site")
	var intake: PlaceStructureCommand = PlaceStructureCommand.new(NewGame.FARM, &"sea_intake", Vector2i(x, y))
	assert_eq(intake.validate(world), "", "the player can build the sea intake there")


func test_the_zones_follow_gdd_7() -> void:
	var def: MapDef = world.content.map_def(NewGame.FARM)
	var names: Array[StringName] = []
	names.assign(def.zones.keys())
	names.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	assert_eq(names, [&"coast", &"farmyard", &"hills", &"lowlands", &"town"] as Array[StringName])
	# The owned land holds the coast: sea or shallows, sand and land.
	var counts: Dictionary[int, int] = {}
	var owned: Rect2i = def.zones[&"farmyard"]
	for ty: int in range(owned.position.y, owned.end.y):
		for tx: int in range(owned.position.x, owned.end.x):
			var t: int = farm.terrain_at(tx, ty)
			counts[t] = counts.get(t, 0) + 1
	assert_gt(DataRead.as_int(counts.get(WorldGrid.Terrain.SHALLOW, 0)), 0, "the coast is in the starting land")
	assert_gt(DataRead.as_int(counts.get(WorldGrid.Terrain.SAND, 0)), 0)
	assert_gt(DataRead.as_int(counts.get(WorldGrid.Terrain.LAND, 0)), 2000, "mostly buildable land")
	assert_eq(farm.terrain_at(0, 128), WorldGrid.Terrain.SEA, "sea to the west")
	assert_gt(_count_in(def.zones[&"hills"], WorldGrid.Terrain.ROCK), 200, "rocky hills")
	assert_eq(_count_in(def.zones[&"lowlands"], WorldGrid.Terrain.ROCK), 0, "clear lowlands for fields")
	assert_gt(_count_in(def.zones[&"town"], WorldGrid.Terrain.ROAD), 200, "town streets")
	var shack: PlacedStructure = farm.structures_of(&"shack")[0]
	assert_true(def.zones[&"town"].grow(4).intersects(shack.rect()), "the shack stands at the town edge")


func test_a_player_can_build_in_the_farmyard() -> void:
	var w: SimWorld = NewGame.create_world(3)
	var cmd: PlaceStructureCommand = PlaceStructureCommand.new(NewGame.FARM, &"round_tank", Vector2i(50, 104))
	w.commands.push(cmd)
	w.step()
	assert_ne(cmd.placed_id, EntityStore.NONE, "placed")
	assert_eq(WalletSystem.balance(w), 16000)
	var outside: PlaceStructureCommand = PlaceStructureCommand.new(NewGame.FARM, &"round_tank", Vector2i(120, 104))
	assert_eq(outside.validate(w), "You don't own this land")


func test_maps_have_staff_entrances() -> void:
	assert_eq(world.content.map_def(NewGame.FARM).staff_entrance, Vector2i(60, 131), "the farm gate")
	assert_eq(world.content.map_def(NewGame.SHACK).staff_entrance, Vector2i(12, 10), "inside the front door")
	for map_id: StringName in world.map_ids():
		var entrance: Vector2i = world.content.map_def(map_id).staff_entrance
		var grid: PathGrid = PathGrid.build(world, map_id)
		assert_true(grid != null and grid.is_walkable(entrance), "the staff entrance of %s is walkable" % String(map_id))


func _count_in(rect: Rect2i, terrain: int) -> int:
	var n: int = 0
	for ty: int in range(rect.position.y, rect.end.y):
		for tx: int in range(rect.position.x, rect.end.x):
			if farm.terrain_at(tx, ty) == terrain:
				n += 1
	return n
