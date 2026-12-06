class_name ToonTiles
extends RefCounted
## Tile meshes for TerrainView in the G1 look (ART §3, §4, §4a): palette-UV
## blocks drawn with the shared toon material, so PixelDetail patterns (grass
## blades, sand speckle, path gravel) and the dithered toon bands apply.
##
## - Land kinds keep PlaceholderTiles' top heights (the cursor and the
##   structure boxes use those) but have flat tops with no bevel, so the
##   lawn reads as one surface instead of a tile grid. Rocks keep a bevel.
## - Water kinds are drawn as their *seabed*. The sea surface is one big
##   water_sea plane at PlaceholderTiles.WATER_Y (WorldView), which colours
##   itself by the depth to these blocks: shallows over SHALLOW, the mid band
##   over SEA, the deep band past the map edge, and foam where the water
##   meets a land block.
## - Each face is a single palette swatch ref ("name" or "name:tone").
##   Per-tile instance colours (PlaceholderTiles.tile_color) are ignored by the
##   toon shader; pixel detail gives the variation instead.

## Water depth over SHALLOW tiles (m): water_sea's shallow band.
const SHALLOW_DEPTH: float = 0.26
## Water depth over SEA tiles (m): water_sea's deep band.
const SEA_DEPTH: float = 1.25
## Depth of the open-sea floor outside the map (m): the deep band.
const OCEAN_FLOOR_DEPTH: float = 1.6
## Bottom of every block (m), below the deepest seabed tile.
const BLOCK_BOTTOM: float = -1.8
## Land blocks (not rocks) get a skirt past their edges: a steep bank down to
## just above the water line within SKIRT_BANK (m), then a gentle underwater
## beach slope reaching SKIRT_OUT (m) and dropping SKIRT_DROP (m). The slope
## gives the shore its foam line and shallow band; next to other land the
## skirt hides inside the neighbour.
const SKIRT_OUT: float = 1.0
## How far (m) the underwater slope drops over SKIRT_OUT.
const SKIRT_DROP: float = 0.8
## Width (m) of the steep bank down to the water line.
const SKIRT_BANK: float = 0.06
## Height (m) above the water where the bank ends and the slope starts.
const SKIRT_WATERLINE: float = 0.03
## The skirt starts this far (m) below the block top, so it never z-fights
## with a neighbour's top face at the shared edge.
const SKIRT_SINK: float = 0.02

## Per TerrainSource.Kind: [top swatch, side swatch, bevel swatch, bevel (m)].
const STYLE: Array[Array] = [
	["sand_dark:3", "sand_dark:3", "", 0.0],      # SEA: seabed
	["sand_light", "sand_dark:3", "", 0.0],       # SHALLOW: seabed
	["sand_light", "sand_dark", "", 0.0],         # SAND
	["grass_mid", "grass_dark", "", 0.0],         # LAND
	["stone", "stone:2", "stone:0", 0.12],        # ROCK
	["sand_light:2", "sand_dark", "", 0.0],       # ROAD (path pattern)
]


## Top height of the drawn block for `kind`: the land top, or the seabed.
static func block_top(kind: int) -> float:
	if kind == TerrainSource.Kind.SEA:
		return PlaceholderTiles.WATER_Y - SEA_DEPTH
	if kind == TerrainSource.Kind.SHALLOW:
		return PlaceholderTiles.WATER_Y - SHALLOW_DEPTH
	return PlaceholderTiles.top_height(kind)


## The shared toon material (palette atlas, pixel detail in pixel mode).
static func material() -> Material:
	return ToonMaterials.get_material(ToonMaterials.TOON)


## Builds the tile mesh for `kind`, centred on the tile (x and z in [-0.5, 0.5]).
static func build_mesh(kind: int) -> ArrayMesh:
	var style: Array = STYLE[kind]
	var bevel: float = style[3]
	var half: float = 0.44 if kind == TerrainSource.Kind.ROCK else 0.5
	var top: float = block_top(kind)
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inner: float = half - bevel
	var shoulder: float = top - bevel
	var corners: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	var top_face: Array[Vector3] = []
	for c: Vector2 in corners:
		top_face.append(Vector3(c.x * inner, top, c.y * inner))
	_quad(st, top_face, Vector3.UP, str(style[0]))
	for i: int in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var out: Vector3 = Vector3(a.x + b.x, 0.0, a.y + b.y) * 0.5
		if bevel > 0.0:
			_quad(st, [Vector3(a.x * inner, top, a.y * inner), Vector3(b.x * inner, top, b.y * inner),
					Vector3(b.x * half, shoulder, b.y * half), Vector3(a.x * half, shoulder, a.y * half)],
					(out + Vector3.UP).normalized(), str(style[2]))
		_quad(st, [Vector3(a.x * half, shoulder, a.y * half), Vector3(b.x * half, shoulder, b.y * half),
				Vector3(b.x * half, BLOCK_BOTTOM, b.y * half), Vector3(a.x * half, BLOCK_BOTTOM, a.y * half)],
				out, str(style[1]))
	if not TerrainSource.is_water(kind) and kind != TerrainSource.Kind.ROCK:
		_skirt(st, half, top, "grass_dark" if kind == TerrainSource.Kind.LAND else "sand_dark")
	return st.commit()


## The skirt around a land block (see SKIRT_OUT): a profile of (distance out,
## height) points, swept along each edge, with chamfered corners.
static func _skirt(st: SurfaceTool, half: float, top: float, swatch: String) -> void:
	var start: float = top - SKIRT_SINK
	var bank_y: float = minf(start, PlaceholderTiles.WATER_Y + SKIRT_WATERLINE)
	var profile: Array[Vector2] = [Vector2(0.0, start)]
	if bank_y < start - 0.001:
		profile.append(Vector2(SKIRT_BANK, bank_y))
	profile.append(Vector2(SKIRT_OUT, bank_y - SKIRT_DROP))
	var corners: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	for i: int in 4:
		var a: Vector2 = corners[i] * half
		var b: Vector2 = corners[(i + 1) % 4] * half
		var n: Vector2 = (corners[i] + corners[(i + 1) % 4]) * 0.5
		var n_next: Vector2 = (corners[(i + 1) % 4] + corners[(i + 2) % 4]) * 0.5
		var facing: Vector3 = Vector3(n.x, 1.0, n.y)
		var corner_facing: Vector3 = Vector3(n.x + n_next.x, 1.0, n.y + n_next.y)
		for k: int in profile.size() - 1:
			var p: Vector2 = profile[k]
			var q: Vector2 = profile[k + 1]
			# The edge strip.
			_quad(st, [_at(a, n, p), _at(b, n, p), _at(b, n, q), _at(a, n, q)], facing, swatch)
			# The corner at b, between this edge and the next one.
			var q1: Vector3 = _at(b, n, q)
			var q2: Vector3 = _at(b, n_next, q)
			if p.x <= 0.0:
				_tri(st, _at(b, n, p), q1, q2, corner_facing, swatch)
			else:
				var p1: Vector3 = _at(b, n, p)
				var p2: Vector3 = _at(b, n_next, p)
				_tri(st, p1, q1, q2, corner_facing, swatch)
				_tri(st, p1, q2, p2, corner_facing, swatch)


## A point of the skirt profile: `edge_point` (x, z) pushed `profile.x` metres
## along `normal`, at height `profile.y`.
static func _at(edge_point: Vector2, normal: Vector2, profile: Vector2) -> Vector3:
	var xz: Vector2 = edge_point + normal * profile.x
	return Vector3(xz.x, profile.y, xz.y)


## A flat open-sea floor of `size` metres, centred on the origin, at the deep
## band (for the sea outside the map).
static func build_ocean_floor(size: float) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h: float = size * 0.5
	var y: float = PlaceholderTiles.WATER_Y - OCEAN_FLOOR_DEPTH
	_quad(st, [Vector3(-h, y, -h), Vector3(h, y, -h), Vector3(h, y, h), Vector3(-h, y, h)],
			Vector3.UP, "sand_dark:3")
	return st.commit()


## Adds a quad with a flat normal and one palette swatch. `facing` only picks
## the front side; the winding follows Godot's clockwise-front convention.
static func _quad(st: SurfaceTool, p: Array[Vector3], facing: Vector3, swatch: String) -> void:
	var normal: Vector3 = (p[1] - p[0]).cross(p[2] - p[0]).normalized()
	if normal.dot(facing) < 0.0:
		normal = -normal
	var order: PackedInt32Array = [0, 1, 2, 0, 2, 3]
	if (p[1] - p[0]).cross(p[2] - p[0]).dot(normal) > 0.0:
		order = [0, 2, 1, 0, 3, 2]
	var uv: Vector2 = Palette.uv_ref(swatch)
	for i: int in order:
		st.set_normal(normal)
		st.set_uv(uv)
		st.set_color(Color.WHITE)
		st.add_vertex(p[i])


## Adds one triangle with a flat normal (front side toward `facing`).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, facing: Vector3, swatch: String) -> void:
	var normal: Vector3 = (b - a).cross(c - a).normalized()
	if normal.dot(facing) < 0.0:
		normal = -normal
	var pts: Array[Vector3] = [a, b, c]
	if (b - a).cross(c - a).dot(normal) > 0.0:
		pts = [a, c, b]
	var uv: Vector2 = Palette.uv_ref(swatch)
	for p: Vector3 in pts:
		st.set_normal(normal)
		st.set_uv(uv)
		st.set_color(Color.WHITE)
		st.add_vertex(p)
