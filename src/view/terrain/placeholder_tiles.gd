class_name PlaceholderTiles
extends RefCounted
## Placeholder tile meshes and colours for TerrainView, until M0-09's final
## tile models and toon shader replace them.
##
## - Land tiles are blocks with a small bevel on the top edges, so single
##   tiles stay readable at the default zoom.
## - Water tiles are flat quads at the water level.
## - Colours come from the ART §3 palette. Each tile gets a small brightness
##   jitter through the MultiMesh instance colour.
## - Every mesh carries white-to-grey vertex colours (top, bevel, sides) that
##   multiply the instance colour, so all kinds share one material.

## Height of the water surface (sea and shallows).
const WATER_Y: float = -0.25
## Bottom of the land blocks. Only seen at the coast and the map edge.
const BLOCK_BOTTOM: float = -0.6

## Top height per Kind (indexed by TerrainSource.Kind).
const TOP_HEIGHT: PackedFloat32Array = [WATER_Y, WATER_Y, 0.0, 0.06, 0.7, 0.03]
## Base colour per Kind, from the ART §3 palette:
## sea deep, sea shallow, sand, grass, stone (one step down its ramp), stone.
const BASE_COLOR: PackedColorArray = [
	Color("#1B6E8A"), Color("#6FD6D0"), Color("#F2D49B"),
	Color("#7BC95F"), Color("#9C9993"), Color("#B8B5AE"),
]
## Strength of the per-tile brightness jitter per Kind.
const JITTER: PackedFloat32Array = [0.02, 0.025, 0.035, 0.035, 0.06, 0.03]

const _TOP_SHADE: float = 1.0
const _BEVEL_SHADE: float = 0.9
const _SIDE_SHADE: float = 0.72
const _JITTER_SALT: int = 5


## Height of the top surface of a tile of `kind`.
static func top_height(kind: int) -> float:
	return TOP_HEIGHT[kind]


## Instance colour of tile (x, y) of `kind`: the palette colour with a stable
## brightness jitter.
static func tile_color(kind: int, x: int, y: int) -> Color:
	var j: float = 1.0 + (TileNoise.hash01(x, y, _JITTER_SALT) * 2.0 - 1.0) * JITTER[kind]
	var base: Color = BASE_COLOR[kind]
	return Color(base.r * j, base.g * j, base.b * j, 1.0)


## The shared material: vertex and instance colours as albedo, matte, no
## specular highlight.
static func build_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	mat.metallic_specular = 0.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	return mat


## Builds the tile mesh for `kind`, centred on the tile (x and z in [-0.5, 0.5]).
static func build_mesh(kind: int) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if TerrainSource.is_water(kind):
		var y: float = top_height(kind)
		_quad(st, [Vector3(-0.5, y, -0.5), Vector3(0.5, y, -0.5), Vector3(0.5, y, 0.5),
				Vector3(-0.5, y, 0.5)], Vector3.UP, _TOP_SHADE)
	elif kind == TerrainSource.Kind.ROCK:
		_block(st, 0.44, top_height(kind), 0.12)
	else:
		_block(st, 0.5, top_height(kind), 0.05)
	return st.commit()


## A block from BLOCK_BOTTOM to `top`, `half` wide, with a `bevel` on the top edges.
static func _block(st: SurfaceTool, half: float, top: float, bevel: float) -> void:
	var inner: float = half - bevel
	var shoulder: float = top - bevel
	var corners: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	# Top face.
	var top_face: Array[Vector3] = []
	for c: Vector2 in corners:
		top_face.append(Vector3(c.x * inner, top, c.y * inner))
	_quad(st, top_face, Vector3.UP, _TOP_SHADE)
	# Bevel strips and sides, one per edge.
	for i: int in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var out: Vector3 = Vector3(a.x + b.x, 0.0, a.y + b.y) * 0.5
		_quad(st, [Vector3(a.x * inner, top, a.y * inner), Vector3(b.x * inner, top, b.y * inner),
				Vector3(b.x * half, shoulder, b.y * half), Vector3(a.x * half, shoulder, a.y * half)],
				(out + Vector3.UP).normalized(), _BEVEL_SHADE)
		_quad(st, [Vector3(a.x * half, shoulder, a.y * half), Vector3(b.x * half, shoulder, b.y * half),
				Vector3(b.x * half, BLOCK_BOTTOM, b.y * half), Vector3(a.x * half, BLOCK_BOTTOM, a.y * half)],
				out, _SIDE_SHADE)


## Adds a quad with a flat normal. `facing` only picks which side is the front:
## the winding is fixed up to Godot's clockwise-front convention.
static func _quad(st: SurfaceTool, p: Array[Vector3], facing: Vector3, shade: float) -> void:
	var normal: Vector3 = (p[1] - p[0]).cross(p[2] - p[0]).normalized()
	if normal.dot(facing) < 0.0:
		normal = -normal
	# Godot treats clockwise triangles as front-facing: (b - a) x (c - a) must
	# point away from the normal.
	var order: PackedInt32Array = [0, 1, 2, 0, 2, 3]
	if (p[1] - p[0]).cross(p[2] - p[0]).dot(normal) > 0.0:
		order = [0, 2, 1, 0, 3, 2]
	var color: Color = Color(shade, shade, shade, 1.0)
	for i: int in order:
		st.set_normal(normal)
		st.set_color(color)
		st.add_vertex(p[i])
