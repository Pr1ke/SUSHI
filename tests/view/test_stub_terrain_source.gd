extends GutTest
## The placeholder island (StubTerrainSource): size, determinism, and the rough
## GDD §7 layout the view relies on until M0-05's real map exists.

const K := TerrainSource.Kind

var _src: StubTerrainSource = null


func before_all() -> void:
	_src = StubTerrainSource.new()


func _count_in(rect: Rect2i, kind: int) -> int:
	var n: int = 0
	for y: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			if _src.get_terrain(x, y) == kind:
				n += 1
	return n


func test_map_is_256_square() -> void:
	assert_eq(_src.get_size(), Vector2i(256, 256))
	assert_true(_src.has_tile(0, 0))
	assert_true(_src.has_tile(255, 255))
	assert_false(_src.has_tile(256, 0))
	assert_false(_src.has_tile(0, -1))


func test_generation_is_deterministic() -> void:
	var again: StubTerrainSource = StubTerrainSource.new()
	for y: int in 256:
		for x: int in 256:
			if again.get_terrain(x, y) != _src.get_terrain(x, y):
				fail_test("tile %d,%d differs between two builds" % [x, y])
				return
	pass_test("identical")


func test_every_kind_appears() -> void:
	var whole: Rect2i = Rect2i(Vector2i.ZERO, _src.get_size())
	for kind: int in TerrainSource.KIND_COUNT:
		assert_gt(_count_in(whole, kind), 0, "kind %s" % TerrainSource.Kind.keys()[kind])


func test_sea_runs_along_the_west_side_only() -> void:
	for y: int in 256:
		assert_eq(_src.get_terrain(0, y), K.SEA, "west edge row %d" % y)
	# Nothing east of x = 80 is water.
	assert_eq(_count_in(Rect2i(80, 0, 176, 256), K.SEA) + _count_in(Rect2i(80, 0, 176, 256), K.SHALLOW), 0)


func test_coast_goes_sea_shallow_sand_land_from_west_to_east() -> void:
	for y: int in range(0, 256, 16):
		var order: Array[int] = []
		for x: int in 120:
			var kind: int = _src.get_terrain(x, y)
			if kind == K.ROCK or kind == K.ROAD:
				continue
			if order.is_empty() or order.back() != kind:
				order.append(kind)
		assert_eq(order, [K.SEA, K.SHALLOW, K.SAND, K.LAND] as Array[int], "row %d" % y)


func test_starting_area_has_coast_and_open_ground() -> void:
	# About 64 × 64 around Grandma's place (GDD §7).
	var start: Rect2i = Rect2i(StubTerrainSource.FARMYARD - Vector2i(40, 32), Vector2i(64, 64))
	assert_gt(_count_in(start, K.SAND), 50, "a beach")
	assert_gt(_count_in(start, K.SHALLOW) + _count_in(start, K.SEA), 50, "sea")
	assert_gt(_count_in(start, K.LAND), 1500, "room to build")
	var farm: Vector2i = StubTerrainSource.FARMYARD
	assert_eq(_count_in(Rect2i(farm - Vector2i(8, 8), Vector2i(16, 16)), K.ROCK), 0, "farmyard is clear")


func test_road_links_farmyard_town_and_hills() -> void:
	var reached: Dictionary[Vector2i, bool] = {}
	var queue: Array[Vector2i] = [Vector2i(64, 118)]
	assert_eq(_src.get_terrain(64, 118), K.ROAD, "the road starts at the farmyard")
	while not queue.is_empty():
		var t: Vector2i = queue.pop_back()
		if reached.has(t) or not _src.has_tile(t.x, t.y) or _src.get_terrain(t.x, t.y) != K.ROAD:
			continue
		reached[t] = true
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			queue.append(t + d)
	assert_true(reached.has(Vector2i(86, 236)), "reaches the town streets")
	assert_true(reached.has(Vector2i(204, 64)), "reaches the hills")
	assert_true(reached.has(Vector2i(220, 162)), "reaches the lowland fields")


func test_rocks_cluster_in_the_hills() -> void:
	var hills: Rect2i = Rect2i(StubTerrainSource.HILLS - Vector2i(32, 32), Vector2i(64, 64))
	var lowlands: Rect2i = Rect2i(Vector2i(150, 170), Vector2i(64, 64))
	assert_gt(_count_in(hills, K.ROCK), 3 * _count_in(lowlands, K.ROCK))
	assert_eq(_count_in(Rect2i(StubTerrainSource.TOWN - Vector2i(25, 25), Vector2i(50, 50)), K.ROCK), 0,
			"town lots are clear")
