extends GutTest
## M0-05 content: the farm placeables match CONTENT §4, placement fields are
## read and checked, and map.json problems are reported clearly.

var db: ContentDB


func before_all() -> void:
	db = ContentDB.load_all()


func test_real_data_is_valid() -> void:
	assert_true(db.is_valid(), "\n".join(db.error_lines()))


func test_containers_and_water_devices_content_4() -> void:
	var tank: BuildingDef = db.building(&"round_tank")
	assert_eq([tank.kind, tank.volume_m3, tank.draw_lpm, tank.cost], [&"container", 2.0, 10.0, 4000])
	var well: BuildingDef = db.building(&"well_pump")
	assert_eq([well.supply_lpm, well.water, well.water_temp_c, well.cost, well.running_cost_per_hour],
			[40.0, &"fresh", 12.0, 1500, 5])
	var intake: BuildingDef = db.building(&"sea_intake")
	assert_eq([intake.supply_lpm, intake.water, intake.cost, intake.running_cost_per_hour], [120.0, &"salt", 3000, 10])
	assert_true(is_nan(intake.water_temp_c), "the sea's temperature follows the season")
	assert_eq(intake.placement.terrain, [&"shallow"] as Array[StringName], "built in the shallows")
	var pipe: BuildingDef = db.building(&"pipe")
	assert_eq([pipe.cost, pipe.placement.layer], [20, &"pipe"], "pipes cost 20 per tile")
	assert_eq(db.balance().land_plot_price, 5000, "placeholder land price")


func test_placement_defaults_and_layers() -> void:
	var mill: MachineDef = db.machine(&"rice_mill")
	assert_eq(mill.placement.layer, &"building")
	assert_eq(mill.placement.terrain, [&"land", &"sand", &"floor"] as Array[StringName])
	assert_true(mill.placement.allows_terrain(WorldGrid.Terrain.FLOOR))
	assert_false(mill.placement.allows_terrain(WorldGrid.Terrain.WALL))
	assert_false(mill.placement.allows_terrain(WorldGrid.Terrain.ROAD))
	for id: StringName in [&"field_plot", &"paddy_plot"]:
		var plot: PlaceableDef = db.placeable(id)
		assert_true(plot.is_paintable(), "%s is painted" % id)
		assert_eq(plot.placement.layer_index, WorldGrid.Layer.GROUND)
		assert_true(plot.placement.stacks_on(WorldGrid.Layer.PIPE))
	assert_false(db.placeable(&"round_tank").is_paintable())
	assert_same(db.placeable(&"rice_mill"), db.machine(&"rice_mill"), "placeable() finds machines")
	assert_eq([db.machine(&"rice_mill").input_crates, db.machine(&"rice_mill").output_crates], [4, 4],
			"machine buffers default to 4 crates in and out (M1-08)")
	assert_same(db.placeable(&"shack"), db.building(&"shack"), "and buildings")
	assert_null(db.placeable(&"nothing"))
	assert_false(db.building(&"shack").has_cost(), "the shack is not for sale")


func _errors_with(file: String, text: String) -> PackedStringArray:
	var texts: Dictionary[String, String] = ContentLoader.read_dir(ContentDB.DATA_DIR)
	texts[file] = text
	return ContentDB.from_texts(texts).error_lines()


func _map(fields: String, rows: String = "\"..\", \"~#\"") -> String:
	return ('[{"id": "tiny", "name": "Tiny", "kind": "outdoor", "size": [2, 2], "plot_size": 1,'
			+ ' "legend": {".": "land", "~": "sea", "#": "road"}, %s "rows": [%s]}]') % [fields, rows]


func test_a_small_valid_map_reads() -> void:
	var texts: Dictionary[String, String] = ContentLoader.read_dir(ContentDB.DATA_DIR)
	texts["map.json"] = _map('"start_owned_plots": [[0, 0]], "start_structures": [{"def": "pipe", "at": [1, 0]}],')
	var tiny_db: ContentDB = ContentDB.from_texts(texts)
	assert_true(tiny_db.is_valid(), "\n".join(tiny_db.error_lines()))
	var tiny: MapDef = tiny_db.map_def(&"tiny")
	assert_eq(tiny.terrain, PackedByteArray([WorldGrid.Terrain.LAND, WorldGrid.Terrain.LAND,
			WorldGrid.Terrain.SEA, WorldGrid.Terrain.ROAD]))
	assert_eq(tiny.start_owned_plots, [Vector2i(0, 0)] as Array[Vector2i])
	assert_eq(tiny.start_structures[0].origin, Vector2i(1, 0))


func test_broken_maps_are_reported() -> void:
	var cases: Array[Array] = [
		[_map("", "\"..\", \"~\""), "map.json [tiny] rows[1]: expected 2 ASCII characters (the map width), got 1"],
		[_map("", "\"..\""), "map.json [tiny] rows: expected 2 rows (the map height), got 1"],
		[_map("", "\"..\", \"~x\""), "map.json [tiny] rows[1]: character \"x\" at x 1 is not in the legend"],
		[_map('"start_structures": [{"def": "castle", "at": [0, 0]}],'),
				"map.json [tiny] start_structures[0].def: unknown machine or building \"castle\""],
		[_map('"start_areas": [{"def": "round_tank", "rect": [0, 0, 1, 1]}],'),
				"map.json [tiny] start_areas[0].def: \"round_tank\" is not paintable: use start_structures"],
		[_map('"start_structures": [{"def": "round_tank", "at": [1, 1]}],'),
				"map.json [tiny] start_structures[0]: round_tank at [P: (1, 1), S: (3, 3)] doesn't fit inside the 2x2 map"],
		[_map('"start_owned_plots": [[2, 0]],'),
				"map.json [tiny] start_owned_plots[0]: expected a plot [x, y] inside 2x2 plots, got [2, 0]"],
		[_map('"start_structures": [{"def": "well_pump", "at": [0, 0], "interior_map": "x"}],'),
				"map.json [tiny] start_structures[0].interior_map: only a restaurant building or an export dock can link an interior map"],
		[('[{"id": "room", "name": "Room", "kind": "interior", "size": [1, 1], "plot_size": 8,'
				+ ' "legend": {"_": "floor"}, "rows": ["_"]}]'),
				"map.json [room] plot_size: interior maps have no land plots"],
	]
	for c: Array in cases:
		var lines: PackedStringArray = _errors_with("map.json", str(c[0]))
		assert_eq(lines, PackedStringArray([str(c[1])]), str(c[1]))


func test_a_facade_must_link_an_interior_map() -> void:
	var texts: Dictionary[String, String] = ContentLoader.read_dir(ContentDB.DATA_DIR)
	texts["map.json"] = texts["map.json"].replace('"interior_map": "shack"', '"interior_map": "farm"')
	var lines: PackedStringArray = ContentDB.from_texts(texts).error_lines()
	# Every start structure with "interior_map": "shack" now says "farm" — the
	# dock (M1-17) links one too, so there are two entries.
	assert_eq(lines, PackedStringArray([
			"map.json [farm] start_structures[9].interior_map: \"farm\" is not an interior map of map.json",
			"map.json [farm] start_structures[10].interior_map: \"farm\" is not an interior map of map.json"]))


func test_machine_and_building_ids_must_not_collide() -> void:
	var texts: Dictionary[String, String] = ContentLoader.read_dir(ContentDB.DATA_DIR)
	var entries: Array = DataRead.as_array(JSON.parse_string(texts["buildings.json"]))
	entries.append({"id": "rice_mill", "name": "Mill shed", "kind": "storage", "storage": "ambient", "capacity": 4,
			"category": "farm", "unlock": "start"})
	texts["buildings.json"] = JSON.stringify(entries)
	assert_eq(ContentDB.from_texts(texts).error_lines(), PackedStringArray([
		"buildings.json [rice_mill] id: also used by a machine: machine and building ids must be unique together"]))


func test_machine_buffer_fields_are_read_and_checked() -> void:
	var texts: Dictionary[String, String] = ContentLoader.read_dir(ContentDB.DATA_DIR)
	var entries: Array = DataRead.as_array(JSON.parse_string(texts["machines.json"]))
	for entry: Dictionary in entries:
		if str(entry.get("id")) == "rice_mill":
			entry["input_crates"] = 2
			entry["output_crates"] = 9
	entries.append({"id": "tiny_press", "name": "Tiny press", "category": "farm", "recipe_group": "press",
			"minutes": 1.0, "needs_operator": false, "input_crates": 0, "unlock": "start"})
	texts["machines.json"] = JSON.stringify(entries)
	var db2: ContentDB = ContentDB.from_texts(texts)
	var mill: MachineDef = db2.machine(&"rice_mill")
	assert_eq([mill.input_crates, mill.output_crates], [2, 9], "explicit crate counts are read")
	assert_eq(db2.machine(&"fillet_station").input_crates, 4, "and default to 4")
	assert_true(db2.error_lines().has("machines.json [tiny_press] input_crates: must be >= 1, got 0"),
			str(db2.error_lines()))


func test_bad_placement_fields_are_reported() -> void:
	var texts: Dictionary[String, String] = ContentLoader.read_dir(ContentDB.DATA_DIR)
	var entries: Array = DataRead.as_array(JSON.parse_string(texts["buildings.json"]))
	entries.append({"id": "odd", "name": "Odd", "kind": "plot", "category": "farm", "layer": "building",
			"terrain": ["lava"], "stacks_with": ["ground"], "volume_m3": 3, "unlock": "start"})
	texts["buildings.json"] = JSON.stringify(entries)
	var lines: PackedStringArray = ContentDB.from_texts(texts).error_lines()
	assert_true(lines.has("buildings.json [odd] volume_m3: doesn't apply to a plot building"), str(lines))
	assert_true(lines.has("buildings.json [odd] terrain[0]: must be one of sea, shallow, sand, land, rock, road, floor, wall, got \"lava\""), str(lines))
	assert_true(lines.has("buildings.json [odd] layer: a plot must be on the ground layer"), str(lines))
