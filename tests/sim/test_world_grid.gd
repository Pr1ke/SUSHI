extends GutTest
## WorldGrid (M0-05): footprints and rotation, land plots, occupancy and the
## save form.


func test_rotation_swaps_width_and_depth_on_odd_turns() -> void:
	var size: Vector2i = Vector2i(3, 2)
	assert_eq(WorldGrid.rotated_size(size, 0), Vector2i(3, 2))
	assert_eq(WorldGrid.rotated_size(size, 1), Vector2i(2, 3))
	assert_eq(WorldGrid.rotated_size(size, 2), Vector2i(3, 2))
	assert_eq(WorldGrid.rotated_size(size, 3), Vector2i(2, 3))
	assert_eq(WorldGrid.rotated_size(size, -1), Vector2i(2, 3), "negative turns wrap")
	assert_eq(WorldGrid.footprint_rect(Vector2i(10, 4), size, 1), Rect2i(10, 4, 2, 3))


func test_rotate_offset_turns_clockwise_seen_from_above() -> void:
	# A 3 x 2 footprint. Local (0, 0) is its north-west corner; (2, 0) its north-east.
	var size: Vector2i = Vector2i(3, 2)
	assert_eq(WorldGrid.rotate_offset(Vector2i(0, 0), size, 1), Vector2i(1, 0), "north-west -> north-east")
	assert_eq(WorldGrid.rotate_offset(Vector2i(2, 0), size, 1), Vector2i(1, 2), "north-east -> south-east")
	assert_eq(WorldGrid.rotate_offset(Vector2i(0, 0), size, 2), Vector2i(2, 1), "half turn: opposite corner")
	assert_eq(WorldGrid.rotate_offset(Vector2i(0, 0), size, 3), Vector2i(0, 2), "north-west -> south-west")
	for rotation: int in 4:
		var rotated: Vector2i = WorldGrid.rotated_size(size, rotation)
		var seen: Dictionary[Vector2i, bool] = {}
		for y: int in size.y:
			for x: int in size.x:
				var p: Vector2i = WorldGrid.rotate_offset(Vector2i(x, y), size, rotation)
				assert_true(Rect2i(Vector2i.ZERO, rotated).has_point(p), "rotation %d keeps %s inside" % [rotation, p])
				seen[p] = true
		assert_eq(seen.size(), 6, "rotation %d maps the 6 tiles onto 6 distinct tiles" % rotation)
	# Four quarter turns bring every tile back.
	var local: Vector2i = Vector2i(2, 1)
	var footprint: Vector2i = size
	for i: int in 4:
		local = WorldGrid.rotate_offset(local, footprint, 1)
		footprint = WorldGrid.rotated_size(footprint, 1)
	assert_eq(local, Vector2i(2, 1))


func test_land_plots() -> void:
	var grid: WorldGrid = WorldGrid.new(&"m", Vector2i(20, 16), WorldGrid.KIND_OUTDOOR, 8)
	assert_eq(grid.plot_grid_size(), Vector2i(3, 2), "a partial plot at the edge counts")
	assert_eq(grid.plot_of(17, 9), Vector2i(2, 1))
	assert_eq(grid.plot_rect(Vector2i(2, 1)), Rect2i(16, 8, 4, 8), "clipped to the map")
	assert_false(grid.is_tile_owned(3, 3))
	grid.set_plot_owned(Vector2i(0, 0), true)
	assert_true(grid.is_tile_owned(7, 7))
	assert_false(grid.is_tile_owned(8, 7))
	assert_false(grid.is_tile_owned(-1, 0), "off the map is never owned")
	assert_true(grid.borders_owned_plot(Vector2i(1, 0)))
	assert_false(grid.borders_owned_plot(Vector2i(1, 1)))
	assert_eq(grid.owned_plots(), [Vector2i(0, 0)] as Array[Vector2i])


func test_an_interior_map_has_no_plots_and_counts_as_owned() -> void:
	var room: WorldGrid = WorldGrid.new(&"shack", Vector2i(16, 12), WorldGrid.KIND_INTERIOR, 0, WorldGrid.Terrain.FLOOR)
	assert_false(room.has_plots())
	assert_eq(room.plot_grid_size(), Vector2i.ZERO)
	assert_true(room.is_tile_owned(15, 11))
	assert_false(room.is_tile_owned(16, 0))
	assert_eq(room.count_terrain(WorldGrid.Terrain.FLOOR), 16 * 12)


func test_structures_fill_and_free_their_layer() -> void:
	var grid: WorldGrid = WorldGrid.new(&"m", Vector2i(8, 8))
	var tank: PlacedStructure = _structure(5, &"round_tank", Rect2i(1, 1, 3, 3), WorldGrid.Layer.BUILDING)
	var pipe: PlacedStructure = _structure(6, &"pipe", Rect2i(2, 2, 1, 1), WorldGrid.Layer.PIPE)
	grid.add_structure(tank)
	grid.add_structure(pipe)
	assert_eq(grid.occupant(WorldGrid.Layer.BUILDING, 3, 3), 5)
	assert_eq(grid.occupant(WorldGrid.Layer.PIPE, 2, 2), 6)
	assert_eq(grid.occupant(WorldGrid.Layer.BUILDING, 4, 4), EntityStore.NONE)
	assert_eq(grid.structures_of(&"pipe"), [pipe] as Array[PlacedStructure])
	assert_eq(grid.remove_structure(5), tank)
	assert_eq(grid.occupant(WorldGrid.Layer.BUILDING, 2, 2), EntityStore.NONE)
	assert_eq(grid.occupant(WorldGrid.Layer.PIPE, 2, 2), 6, "other layers are untouched")
	assert_null(grid.remove_structure(5))


func test_terrain_runs_round_trip() -> void:
	var bytes: PackedByteArray = PackedByteArray([0, 0, 0, 1, 2, 2, 7, 0])
	var runs: Array = WorldGrid.encode_runs(bytes)
	assert_eq(runs, [0, 3, 1, 1, 2, 2, 7, 1, 0, 1])
	assert_eq(WorldGrid.decode_runs(runs), bytes)
	var as_json: Array = DataRead.as_array(JSON.parse_string(JSON.stringify(runs)))
	assert_eq(WorldGrid.decode_runs(as_json), bytes, "JSON floats are accepted")
	assert_eq(WorldGrid.encode_runs(PackedByteArray()), [])


func test_save_form_round_trips_and_rebuilds_occupancy() -> void:
	var grid: WorldGrid = GridTestSupport.small_map(&"farm")
	grid.add_structure(_structure(3, &"round_tank", Rect2i(4, 3, 3, 3), WorldGrid.Layer.BUILDING))
	var facade: PlacedStructure = _structure(4, &"shack", Rect2i(4, 0, 2, 2), WorldGrid.Layer.BUILDING)
	facade.interior_map_id = &"shack"
	grid.add_structure(facade)
	var text: String = JSON.stringify(grid.to_dict())
	var back: WorldGrid = WorldGrid.from_dict(DataRead.as_dict(JSON.parse_string(text)))
	assert_eq(Canonical.to_text(back.to_dict()), Canonical.to_text(grid.to_dict()))
	assert_eq(back.terrain_at(0, 5), WorldGrid.Terrain.SHALLOW)
	assert_eq(back.terrain_at(5, 2), WorldGrid.Terrain.ROCK)
	assert_true(back.is_plot_owned(Vector2i(0, 0)))
	assert_false(back.is_plot_owned(Vector2i(1, 0)))
	assert_eq(back.occupant(WorldGrid.Layer.BUILDING, 6, 5), 3, "occupancy is rebuilt from the structures")
	assert_eq(back.structure(4).interior_map_id, &"shack")


func _structure(id: int, def: StringName, rect: Rect2i, layer: int) -> PlacedStructure:
	var s: PlacedStructure = PlacedStructure.new()
	s.id = id
	s.def_id = def
	s.origin = rect.position
	s.size = rect.size
	s.layer = layer
	return s
