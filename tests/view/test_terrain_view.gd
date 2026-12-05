extends GutTest
## TerrainView chunking: one MultiMeshInstance3D per terrain kind per 32 × 32
## chunk (TECH §5), partial chunks at the map edge, and dirty-chunk rebuilds.


## A small map (not a multiple of the chunk size) with every kind on it.
class FakeTerrain:
	extends TerrainSource
	var size: Vector2i = Vector2i(40, 35)
	var tiles: PackedByteArray = PackedByteArray()

	func _init() -> void:
		tiles.resize(size.x * size.y)
		for y: int in size.y:
			for x: int in size.x:
				tiles[y * size.x + x] = (x + 2 * y) % TerrainSource.KIND_COUNT

	func get_size() -> Vector2i:
		return size

	func get_terrain(x: int, y: int) -> int:
		return tiles[y * size.x + x]

	func set_terrain(x: int, y: int, kind: int) -> void:
		tiles[y * size.x + x] = kind


var _view: TerrainView = null
var _source: FakeTerrain = null


func before_each() -> void:
	_source = FakeTerrain.new()
	_view = TerrainView.new()
	add_child_autofree(_view)
	_view.set_source(_source)


func _expected_count(rect: Rect2i, kind: int) -> int:
	var n: int = 0
	for y: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			if _source.get_terrain(x, y) == kind:
				n += 1
	return n


func test_chunk_grid_covers_partial_edge_chunks() -> void:
	assert_eq(_view.get_chunk_grid_size(), Vector2i(2, 2))
	assert_eq(_view.get_chunk(Vector2i(1, 1)).rect, Rect2i(32, 32, 8, 3))
	assert_null(_view.get_chunk(Vector2i(2, 0)))


func test_one_multimesh_per_kind_per_chunk_with_the_right_counts() -> void:
	for cy: int in 2:
		for cx: int in 2:
			var chunk: TerrainChunk = _view.get_chunk(Vector2i(cx, cy))
			assert_eq(chunk.position, Vector3(cx * 32, 0, cy * 32))
			for kind: int in TerrainSource.KIND_COUNT:
				var expected: int = _expected_count(chunk.rect, kind)
				assert_eq(chunk.get_count(kind), expected, "chunk %d,%d kind %d" % [cx, cy, kind])
				var mmi: MultiMeshInstance3D = chunk.get_instance(kind)
				if expected == 0:
					assert_null(mmi)
					continue
				assert_eq(mmi.multimesh.instance_count, expected)
				assert_true(mmi.multimesh.use_colors)
				assert_eq(mmi.multimesh.transform_format, MultiMesh.TRANSFORM_3D)
				assert_not_null(mmi.multimesh.mesh)


func test_every_tile_is_drawn_exactly_once() -> void:
	var total: int = 0
	for kind: int in TerrainSource.KIND_COUNT:
		total += _view.get_total_count(kind)
	assert_eq(total, 40 * 35)


func test_instances_sit_on_their_tile_centres() -> void:
	# The dummy renderer of a headless run may not keep buffers; check when it does.
	var chunk: TerrainChunk = _view.get_chunk(Vector2i(1, 0))
	var mmi: MultiMeshInstance3D = chunk.get_instance(_source.get_terrain(32, 0))
	var buffer: PackedFloat32Array = mmi.multimesh.buffer
	if buffer.is_empty():
		pass_test("renderer keeps no MultiMesh buffers in this run")
		return
	# Tile (32, 0) is the first tile of chunk (1, 0): local centre (0.5, y, 0.5).
	assert_almost_eq(buffer[3], 0.5, 1e-5)
	assert_almost_eq(buffer[11], 0.5, 1e-5)
	assert_almost_eq(buffer[0], 1.0, 1e-5, "identity basis")


func test_mark_tile_dirty_rebuilds_only_that_chunk() -> void:
	watch_signals(_view)
	var before_rock: int = _view.get_chunk(Vector2i(1, 1)).get_count(TerrainSource.Kind.ROCK)
	var old_kind: int = _source.get_terrain(33, 33)
	assert_ne(old_kind, TerrainSource.Kind.ROCK, "fixture: the tile isn't rock yet")
	_source.set_terrain(33, 33, TerrainSource.Kind.ROCK)
	_view.mark_tile_dirty(33, 33)
	_view.mark_tile_dirty(34, 34)
	_view.rebuild_dirty()
	var coords: Array[Vector2i] = [Vector2i(1, 1)]
	assert_signal_emitted_with_parameters(_view, "chunks_rebuilt", [coords])
	assert_eq(_view.get_chunk(Vector2i(1, 1)).get_count(TerrainSource.Kind.ROCK), before_rock + 1)


func test_off_map_dirty_tiles_are_ignored() -> void:
	watch_signals(_view)
	_view.mark_tile_dirty(-1, 0)
	_view.mark_tile_dirty(40, 0)
	_view.rebuild_dirty()
	assert_signal_not_emitted(_view, "chunks_rebuilt")


func test_swapping_the_source_replaces_all_chunks() -> void:
	var other: FakeTerrain = FakeTerrain.new()
	other.size = Vector2i(10, 10)
	other.tiles.resize(100)
	other.tiles.fill(TerrainSource.Kind.SAND)
	_view.set_source(other)
	await wait_process_frames(1)
	assert_eq(_view.get_chunk_grid_size(), Vector2i(1, 1))
	assert_eq(_view.get_total_count(TerrainSource.Kind.SAND), 100)
	assert_eq(_view.get_child_count(), 1, "old chunks are gone")
