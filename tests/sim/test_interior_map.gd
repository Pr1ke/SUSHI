extends GutTest
## M1-09: the shack's interior map (CONTENT §13, GDD §7.2, §9.1) is created by
## a new game next to the farm, holds its starting pieces, and takes placements
## on the same grid and command path as the farm without ever touching it.

var world: SimWorld
var shack: WorldGrid
var farm: WorldGrid


func before_each() -> void:
	world = NewGame.create_world(20261207)
	shack = world.map(NewGame.SHACK)
	farm = world.map(NewGame.FARM)


func test_a_new_game_has_both_maps() -> void:
	assert_eq(world.map_ids(), [NewGame.FARM, NewGame.SHACK] as Array[StringName])
	assert_eq(shack.kind, WorldGrid.KIND_INTERIOR)
	assert_eq(shack.size, Vector2i(16, 12), "CONTENT 5: the interior starts at 16 x 12")
	assert_false(shack.has_plots(), "interiors have no land plots")
	assert_eq(shack.count_terrain(WorldGrid.Terrain.WALL), 16 * 2 + 10 * 2, "a 1-tile wall ring")
	assert_eq(shack.count_terrain(WorldGrid.Terrain.FLOOR), 14 * 10, "a 14 x 10 floor inside")
	var facade: PlacedStructure = farm.structures_of(&"shack")[0]
	assert_eq(facade.interior_map_id, shack.id, "the farm facade links the interior map")


func test_the_shack_starts_with_the_content_13_pieces() -> void:
	var problems: PackedStringArray = NewGame.build_map(SimWorld.create_default(1),
			world.content.map_def(NewGame.SHACK))
	assert_eq(problems, PackedStringArray(), "every starting piece passes the placement checks")
	for def_id: StringName in [&"fridge", &"rice_cooker", &"nigiri_station", &"maki_station", &"pass",
			&"wash_station", &"waste_bin", &"counter", &"table_2", &"door"]:
		assert_eq(shack.structures_of(def_id).size(), 1, "one %s" % def_id)
	var seats: int = 0
	for s: PlacedStructure in shack.structures():
		var b: BuildingDef = world.content.building(s.def_id)
		if b != null and b.kind == &"seating":
			seats += b.seats
	assert_eq(seats, 6, "a 4-seat counter and a table for 2")
	var door: PlacedStructure = shack.structures_of(&"door")[0]
	assert_eq(shack.terrain_at(door.origin.x, door.origin.y), WorldGrid.Terrain.WALL, "the door is in a wall")
	assert_eq(door.origin.y, shack.size.y - 1, "in the front (south) wall")


func test_the_import_hatch_site_is_reserved_in_the_back_wall() -> void:
	var def: MapDef = world.content.map_def(NewGame.SHACK)
	assert_true(def.zones.has(&"import_hatch"), "M1-17 places the hatch here")
	var site: Rect2i = def.zones[&"import_hatch"]
	assert_eq(site.position.y, 0, "in the back (north) wall")
	for x: int in range(site.position.x, site.end.x):
		assert_eq(shack.terrain_at(x, 0), WorldGrid.Terrain.WALL)
		assert_eq(shack.occupant(WorldGrid.Layer.BUILDING, x, 1), EntityStore.NONE, "its output tile is free")
	# M1-17: the site is no longer reserved — the hatch stands on it.
	var hatches: Array[PlacedStructure] = shack.structures_of(&"import_hatch")
	assert_eq(hatches.size(), 1, "the starting shack has one import hatch")
	var hatch: PlacedStructure = hatches[0]
	assert_eq(hatch.origin, Vector2i(2, 0), "at the reserved site")
	var b: BuildingDef = world.content.building(&"import_hatch")
	assert_eq(b.size, Vector2i(2, 1), "2 x 1, as in CONTENT 5")
	for i: int in b.size.x:
		assert_eq(shack.occupant(WorldGrid.Layer.BUILDING, hatch.origin.x + i, 0), hatch.id, "the hatch occupies its tiles")


func test_a_placement_on_the_shack_never_touches_farm_tiles() -> void:
	var farm_before: String = Canonical.to_text(farm.to_dict())
	var cmd: PlaceStructureCommand = PlaceStructureCommand.new(NewGame.SHACK, &"pass", Vector2i(3, 8), 0)
	assert_eq(GridTestSupport.run(world, cmd), "")
	assert_true(shack.has_structure(cmd.placed_id), "it stands on the shack")
	assert_false(farm.has_structure(cmd.placed_id), "not on the farm")
	for x: int in range(3, 6):
		assert_eq(shack.occupant(WorldGrid.Layer.BUILDING, x, 8), cmd.placed_id)
		assert_eq(farm.occupant(WorldGrid.Layer.BUILDING, x, 8), EntityStore.NONE, "same tile on the farm stays free")
	assert_eq(Canonical.to_text(farm.to_dict()), farm_before, "the farm grid is unchanged")
	assert_eq(WalletSystem.balance(world), 20000 - 1000, "CONTENT 5: the pass costs 1,000")
	# And the other way round: the farm at the same coordinates leaves the shack alone.
	var shack_before: String = Canonical.to_text(shack.to_dict())
	assert_eq(GridTestSupport.run(world, PlaceStructureCommand.new(NewGame.FARM, &"pass", Vector2i(52, 106), 0)), "")
	assert_eq(Canonical.to_text(shack.to_dict()), shack_before)


func test_interior_placement_rules() -> void:
	var cases: Array[Array] = [
		[PlaceStructureCommand.new(NewGame.SHACK, &"pass", Vector2i(0, 5), 0), "Pass can't be built on wall"],
		[PlaceStructureCommand.new(NewGame.SHACK, &"pass", Vector2i(14, 8), 0), "Outside the map"],
		[PlaceStructureCommand.new(NewGame.SHACK, &"pass", Vector2i(9, 7), 0), "Blocked by Table for 2"],
		[PlaceStructureCommand.new(NewGame.SHACK, &"round_tank", Vector2i(10, 4), 0), ""],
		[PlaceStructureCommand.new(NewGame.SHACK, &"pipe", Vector2i(6, 6), 0), "Pipe can't be built on floor"],
		[PlaceStructureCommand.new(NewGame.SHACK, &"door", Vector2i(4, 11), 0), "Front door is not for sale"],
		[PaintAreaCommand.new(NewGame.SHACK, &"field_plot", Rect2i(10, 8, 2, 2)), "Field can't be built on floor"],
	]
	for c: Array in cases:
		var cmd: SimCommand = c[0]
		assert_eq(cmd.validate(world), str(c[1]), str(cmd))
	# A rotated wash station (1 x 2) fits along the east wall.
	assert_eq(GridTestSupport.run(world, PlaceStructureCommand.new(NewGame.SHACK, &"wash_station", Vector2i(14, 6), 1)), "")


func test_the_room_is_fixed() -> void:
	var door: PlacedStructure = shack.structures_of(&"door")[0]
	assert_eq(RemoveStructureCommand.new(NewGame.SHACK, door.id).validate(world),
			"Front door is part of the room and can't be removed")
	var bin: PlacedStructure = shack.structures_of(&"waste_bin")[0]
	assert_eq(GridTestSupport.run(world, RemoveStructureCommand.new(NewGame.SHACK, bin.id)), "", "other pieces can go")
	assert_eq(shack.occupant(WorldGrid.Layer.BUILDING, bin.origin.x, bin.origin.y), EntityStore.NONE)


func test_two_maps_round_trip_through_a_save() -> void:
	GridTestSupport.run(world, PlaceStructureCommand.new(NewGame.SHACK, &"pass", Vector2i(3, 8), 1))
	var loaded: SimWorld = SimWorld.from_dict(DataRead.as_dict(JSON.parse_string(JSON.stringify(world.to_dict()))))
	assert_eq(loaded.state_hash(), world.state_hash())
	assert_eq(loaded.map(NewGame.SHACK).structure_count(), shack.structure_count())
