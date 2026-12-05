class_name TerrainView
extends Node3D
## Draws a TerrainSource as 32 × 32 chunks, with one MultiMeshInstance3D per
## terrain kind per chunk (TECH §5). Chunks are the unit of culling and of
## rebuilds: mark_tile_dirty() rebuilds the tile's chunk on the next frame.
##
## Uses placeholder meshes and colours (PlaceholderTiles) until M0-09's tile
## models land. To show the real map after M0-05, call set_source() with an
## adapter over WorldGrid.

## Emitted after every rebuild, with the chunk coordinates that were rebuilt.
signal chunks_rebuilt(coords: Array[Vector2i])

## Chunk edge length in tiles (TECH §5).
const CHUNK_SIZE: int = 32

var _source: TerrainSource = null
var _chunks: Dictionary[Vector2i, TerrainChunk] = {}
var _dirty: Dictionary[Vector2i, bool] = {}
var _meshes: Array[Mesh] = []


## The source being drawn, or null.
func get_source() -> TerrainSource:
	return _source


## Replaces the source and rebuilds every chunk right away.
func set_source(source: TerrainSource) -> void:
	_source = source
	for chunk: TerrainChunk in _chunks.values():
		remove_child(chunk)
		chunk.queue_free()
	_chunks.clear()
	_dirty.clear()
	if _source == null:
		return
	var grid: Vector2i = get_chunk_grid_size()
	var all: Array[Vector2i] = []
	for cy: int in grid.y:
		for cx: int in grid.x:
			all.append(Vector2i(cx, cy))
	_rebuild(all)


## Number of chunks along x and y (partial chunks at the edges count).
func get_chunk_grid_size() -> Vector2i:
	if _source == null:
		return Vector2i.ZERO
	var map_size: Vector2i = _source.get_size()
	return Vector2i(ceili(float(map_size.x) / CHUNK_SIZE), ceili(float(map_size.y) / CHUNK_SIZE))


## The chunk at a chunk coordinate, or null.
func get_chunk(chunk_coord: Vector2i) -> TerrainChunk:
	return _chunks.get(chunk_coord, null)


## Chunk coordinate that contains tile (x, y).
static func chunk_of(x: int, y: int) -> Vector2i:
	return Vector2i(floori(float(x) / CHUNK_SIZE), floori(float(y) / CHUNK_SIZE))


## Queues the chunk holding tile (x, y) for a rebuild on the next frame.
func mark_tile_dirty(x: int, y: int) -> void:
	if _source != null and _source.has_tile(x, y):
		_dirty[chunk_of(x, y)] = true


## Rebuilds every queued chunk now. Called each frame by _process.
func rebuild_dirty() -> void:
	if _dirty.is_empty():
		return
	var coords: Array[Vector2i] = []
	coords.assign(_dirty.keys())
	_dirty.clear()
	_rebuild(coords)


## Total tiles of `kind` drawn across all chunks.
func get_total_count(kind: int) -> int:
	var total: int = 0
	for chunk: TerrainChunk in _chunks.values():
		total += chunk.get_count(kind)
	return total


func _process(_delta: float) -> void:
	rebuild_dirty()


func _rebuild(coords: Array[Vector2i]) -> void:
	if _meshes.is_empty():
		_build_meshes()
	var map_rect: Rect2i = Rect2i(Vector2i.ZERO, _source.get_size())
	for c: Vector2i in coords:
		var tiles: Rect2i = Rect2i(c * CHUNK_SIZE, Vector2i(CHUNK_SIZE, CHUNK_SIZE)).intersection(map_rect)
		var chunk: TerrainChunk = _chunks.get(c, null)
		if chunk == null:
			chunk = TerrainChunk.new()
			add_child(chunk)
			_chunks[c] = chunk
		chunk.build(_source, c, tiles, _meshes)
	chunks_rebuilt.emit(coords)


func _build_meshes() -> void:
	var material: StandardMaterial3D = PlaceholderTiles.build_material()
	for kind: int in TerrainSource.KIND_COUNT:
		var mesh: ArrayMesh = PlaceholderTiles.build_mesh(kind)
		mesh.surface_set_material(0, material)
		_meshes.append(mesh)
