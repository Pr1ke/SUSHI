class_name TerrainChunk
extends Node3D
## One chunk of terrain (up to 32 × 32 tiles): a MultiMeshInstance3D for each
## terrain kind present in it (TECH §5). Built and rebuilt by TerrainView.
##
## The node sits at the chunk's corner; instances use chunk-local positions.

## Floats per instance in the MultiMesh buffer: a 3 × 4 transform plus a colour.
const FLOATS_PER_INSTANCE: int = 16

## Chunk coordinate (tile coordinate divided by the chunk size).
var coord: Vector2i = Vector2i.ZERO
## Tiles this chunk covers.
var rect: Rect2i = Rect2i()

var _instances: Array[MultiMeshInstance3D] = []
var _counts: PackedInt32Array = PackedInt32Array()


## (Re)builds the chunk's MultiMeshes from `source`. `meshes` holds one tile
## mesh per TerrainSource.Kind.
func build(source: TerrainSource, chunk_coord: Vector2i, tiles: Rect2i, meshes: Array[Mesh]) -> void:
	coord = chunk_coord
	rect = tiles
	position = Vector3(float(tiles.position.x), 0.0, float(tiles.position.y))
	name = "Chunk_%d_%d" % [chunk_coord.x, chunk_coord.y]
	_clear()

	# Pass 1: the kind of every tile, and how many of each kind there are.
	var kinds: PackedByteArray = PackedByteArray()
	kinds.resize(tiles.size.x * tiles.size.y)
	_counts.resize(TerrainSource.KIND_COUNT)
	_counts.fill(0)
	var i: int = 0
	for y: int in range(tiles.position.y, tiles.end.y):
		for x: int in range(tiles.position.x, tiles.end.x):
			var kind: int = source.get_terrain(x, y)
			kinds[i] = kind
			_counts[kind] += 1
			i += 1

	# Pass 2: one MultiMesh per kind present.
	_instances.resize(TerrainSource.KIND_COUNT)
	for kind: int in TerrainSource.KIND_COUNT:
		if _counts[kind] == 0:
			continue
		var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		mmi.name = str(TerrainSource.Kind.keys()[kind])
		mmi.multimesh = _build_multimesh(kind, kinds, meshes[kind])
		# Flat tiles gain nothing from casting shadows; rocks stand up.
		var casts: bool = kind == TerrainSource.Kind.ROCK
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if casts \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		_instances[kind] = mmi


## Number of tiles of `kind` in this chunk.
func get_count(kind: int) -> int:
	if _counts.is_empty():
		return 0
	return _counts[kind]


## The MultiMeshInstance3D drawing `kind`, or null if the chunk has none.
func get_instance(kind: int) -> MultiMeshInstance3D:
	if _instances.is_empty():
		return null
	return _instances[kind]


func _build_multimesh(kind: int, kinds: PackedByteArray, mesh: Mesh) -> MultiMesh:
	var buffer: PackedFloat32Array = PackedFloat32Array()
	buffer.resize(_counts[kind] * FLOATS_PER_INSTANCE)
	var o: int = 0
	var j: int = 0
	for ly: int in rect.size.y:
		for lx: int in rect.size.x:
			if kinds[j] == kind:
				var c: Color = PlaceholderTiles.tile_color(kind, rect.position.x + lx, rect.position.y + ly)
				# Row-major 3 × 4 transform (identity basis, tile centre), then the colour.
				buffer[o] = 1.0
				buffer[o + 3] = float(lx) + 0.5
				buffer[o + 5] = 1.0
				buffer[o + 10] = 1.0
				buffer[o + 11] = float(ly) + 0.5
				buffer[o + 12] = c.r
				buffer[o + 13] = c.g
				buffer[o + 14] = c.b
				buffer[o + 15] = 1.0
				o += FLOATS_PER_INSTANCE
			j += 1
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = _counts[kind]
	mm.buffer = buffer
	return mm


func _clear() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.free()  # nothing else holds it; free now so no orphans linger
	_instances.clear()
