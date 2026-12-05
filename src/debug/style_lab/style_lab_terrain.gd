class_name StyleLabTerrain
extends RefCounted
## Builds the style frame's ground as one palette-UV mesh (ART §10.3: terrain is
## code-built). Grass is a flat plateau at y = 0 with a turf lip where it meets
## the beach; sand slopes down under the sea; paddy tiles sink into a mud basin
## with earth bunds around the group.
##
## This is the look reference for the real TerrainView (M0-06 and later): the
## same heights, lip and palette swatches can be produced per chunk.

## Tile types in the map strings.
const GRASS: String = "G"
const SAND: String = "S"
const WATER: String = "W"
const PADDY: String = "P"
const PATH: String = "D"

## Sea level (m). Water planes sit here.
const SEA_LEVEL: float = -0.3
## Grass top.
const GRASS_Y: float = 0.0
## Sand right at the grass edge (the turf lip height is GRASS_Y - this).
const SAND_TOP: float = -0.1
## Paddy mud floor.
const PADDY_FLOOR: float = -0.14
## Paddy water surface.
const PADDY_WATER: float = -0.035

var _tiles: Dictionary = {}  # Vector2i -> String
var _min: Vector2i
var _max: Vector2i
var _corner_h: Dictionary = {}  # Vector2i corner -> float
var _noise: FastNoiseLite
var _st: SurfaceTool


## `rows`: map strings, one per z row; `origin` is the tile coordinate of the
## first character of the first row.
func _init(rows: PackedStringArray, origin: Vector2i) -> void:
	_noise = FastNoiseLite.new()
	_noise.seed = 7
	_noise.frequency = 0.12
	_min = origin
	_max = origin
	for j: int in rows.size():
		var row: String = rows[j]
		for i: int in row.length():
			var t: Vector2i = origin + Vector2i(i, j)
			_tiles[t] = row[i]
			_max = Vector2i(maxi(_max.x, t.x), maxi(_max.y, t.y))


## Returns the tile type at `t` (outside the map: water).
func tile(t: Vector2i) -> String:
	return _tiles.get(t, WATER)


## Returns true for tiles at grass height (grass, path, paddy surroundings).
func is_land(t: Vector2i) -> bool:
	var k: String = tile(t)
	return k == GRASS or k == PATH or k == PADDY


## Builds and returns the ground mesh (palette UVs, flat-shaded).
func build_mesh() -> ArrayMesh:
	_compute_corner_heights()
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for t: Vector2i in _tiles.keys():
		var k: String = _tiles[t]
		if k == GRASS or k == PATH:
			_land_tile(t, k)
		elif k == PADDY:
			_paddy_tile(t)
		else:
			_slope_tile(t)
	_paddy_bunds()
	_st.generate_normals()
	return _st.commit()


## Returns the AABBs (in tile coordinates) of every paddy group, for the water planes.
func paddy_rects() -> Array[Rect2i]:
	var seen: Dictionary = {}
	var out: Array[Rect2i] = []
	for t: Vector2i in _tiles.keys():
		if _tiles[t] != PADDY or seen.has(t):
			continue
		var rect: Rect2i = Rect2i(t, Vector2i.ONE)
		var stack: Array[Vector2i] = [t]
		seen[t] = true
		while not stack.is_empty():
			var c: Vector2i = stack.pop_back()
			rect = rect.expand(c).expand(c + Vector2i.ONE)
			for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var n: Vector2i = c + d
				if tile(n) == PADDY and not seen.has(n):
					seen[n] = true
					stack.append(n)
		out.append(rect)
	return out


## Returns the ground height under a world position (for placing props).
func height_at(x: float, z: float) -> float:
	var t: Vector2i = Vector2i(floori(x), floori(z))
	var k: String = tile(t)
	if k == GRASS or k == PATH:
		return GRASS_Y
	if k == PADDY:
		return PADDY_FLOOR
	var fx: float = x - float(t.x)
	var fz: float = z - float(t.y)
	var h00: float = _corner_h.get(t, SAND_TOP)
	var h10: float = _corner_h.get(t + Vector2i(1, 0), SAND_TOP)
	var h01: float = _corner_h.get(t + Vector2i(0, 1), SAND_TOP)
	var h11: float = _corner_h.get(t + Vector2i(1, 1), SAND_TOP)
	return lerpf(lerpf(h00, h10, fx), lerpf(h01, h11, fx), fz)


func _compute_corner_heights() -> void:
	# Distance (in tiles) from each corner to the nearest land tile corner.
	var land_corners: Array[Vector2i] = []
	for t: Vector2i in _tiles.keys():
		if is_land(t):
			for c: Vector2i in [t, t + Vector2i(1, 0), t + Vector2i(0, 1), t + Vector2i(1, 1)]:
				land_corners.append(c)
	var land_set: Dictionary = {}
	for c: Vector2i in land_corners:
		land_set[c] = true
	for j: int in range(_min.y, _max.y + 2):
		for i: int in range(_min.x, _max.x + 2):
			var c: Vector2i = Vector2i(i, j)
			if land_set.has(c):
				_corner_h[c] = SAND_TOP
				continue
			var best: float = 99.0
			for r: int in range(1, 7):
				for dj: int in range(-r, r + 1):
					for di: int in range(-r, r + 1):
						if land_set.has(c + Vector2i(di, dj)):
							best = minf(best, Vector2(di, dj).length())
				if best < 98.0:
					break
			var n: float = _noise.get_noise_2d(float(i) * 3.0, float(j) * 3.0) * 0.05
			_corner_h[c] = _beach_profile(best) + n


func _beach_profile(d: float) -> float:
	# 0 at the land edge -> gentle beach -> shelf -> deep water.
	if d <= 1.0:
		return lerpf(SAND_TOP, -0.2, d)
	if d <= 2.2:
		return lerpf(-0.2, -0.46, (d - 1.0) / 1.2)
	return maxf(-0.46 - (d - 2.2) * 0.42, -1.9)


func _land_tile(t: Vector2i, kind: String) -> void:
	var x0: float = float(t.x)
	var z0: float = float(t.y)
	var top: String = _grass_swatch(t)
	if kind == PATH:
		top = "sand_dark" if (t.x + t.y) % 3 != 0 else "sand_dark:0"
	var y: float = GRASS_Y
	_quad(Vector3(x0, y, z0), Vector3(x0 + 1, y, z0), Vector3(x0 + 1, y, z0 + 1), Vector3(x0, y, z0 + 1), top)
	# Turf lip toward lower neighbours (beach or water).
	for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var n: Vector2i = t + d
		if is_land(n):
			continue
		var a: Vector2i
		var b: Vector2i
		if d == Vector2i.RIGHT:
			a = t + Vector2i(1, 1)
			b = t + Vector2i(1, 0)
		elif d == Vector2i.LEFT:
			a = t
			b = t + Vector2i(0, 1)
		elif d == Vector2i.DOWN:
			a = t + Vector2i(0, 1)
			b = t + Vector2i(1, 1)
		else:
			a = t + Vector2i(1, 0)
			b = t
		_lip(a, b, y, _corner_h.get(a, SAND_TOP), _corner_h.get(b, SAND_TOP))


func _lip(a: Vector2i, b: Vector2i, top_y: float, ha: float, hb: float) -> void:
	var pa: Vector3 = Vector3(float(a.x), top_y, float(a.y))
	var pb: Vector3 = Vector3(float(b.x), top_y, float(b.y))
	var mid: float = top_y - 0.045
	var qa: Vector3 = Vector3(pa.x, mid, pa.z)
	var qb: Vector3 = Vector3(pb.x, mid, pb.z)
	# a is on the left and b on the right, seen from outside: TL, TR, BR, BL.
	_quad(pa, pb, qb, qa, "grass_dark")
	_quad(qa, qb, Vector3(pb.x, minf(hb, mid), pb.z), Vector3(pa.x, minf(ha, mid), pa.z), "soil")


func _slope_tile(t: Vector2i) -> void:
	var c00: Vector2i = t
	var c10: Vector2i = t + Vector2i(1, 0)
	var c01: Vector2i = t + Vector2i(0, 1)
	var c11: Vector2i = t + Vector2i(1, 1)
	var p00: Vector3 = Vector3(float(c00.x), _corner_h[c00], float(c00.y))
	var p10: Vector3 = Vector3(float(c10.x), _corner_h[c10], float(c10.y))
	var p01: Vector3 = Vector3(float(c01.x), _corner_h[c01], float(c01.y))
	var p11: Vector3 = Vector3(float(c11.x), _corner_h[c11], float(c11.y))
	_tri(p00, p10, p11, _sand_swatch(p00, p10, p11))
	_tri(p00, p11, p01, _sand_swatch(p00, p11, p01))


func _paddy_tile(t: Vector2i) -> void:
	var x0: float = float(t.x)
	var z0: float = float(t.y)
	var y: float = PADDY_FLOOR
	_quad(Vector3(x0, y, z0), Vector3(x0 + 1, y, z0), Vector3(x0 + 1, y, z0 + 1), Vector3(x0, y, z0 + 1),
			"soil:2" if (t.x + t.y) % 2 == 0 else "soil:3")


func _paddy_bunds() -> void:
	# Earth bunds on the outer edges of each paddy group, half on the grass.
	var w: float = 0.2
	var h: float = 0.09
	for t: Vector2i in _tiles.keys():
		if _tiles[t] != PADDY:
			continue
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if tile(t + d) == PADDY:
				continue
			var cx: float = float(t.x) + 0.5 + float(d.x) * 0.5
			var cz: float = float(t.y) + 0.5 + float(d.y) * 0.5
			var size: Vector3
			if d.x != 0:
				size = Vector3(w, h - PADDY_FLOOR, 1.0 + w)
			else:
				size = Vector3(1.0 + w, h - PADDY_FLOOR, w)
			_box(Vector3(cx, PADDY_FLOOR, cz), size, "grass_mid", "soil")


func _box(bottom_center: Vector3, size: Vector3, top: String, side: String) -> void:
	var hx: float = size.x * 0.5
	var hz: float = size.z * 0.5
	var y0: float = bottom_center.y
	var y1: float = bottom_center.y + size.y
	var b: Vector3 = bottom_center
	var inset: float = 0.035
	var t00: Vector3 = Vector3(b.x - hx + inset, y1, b.z - hz + inset)
	var t10: Vector3 = Vector3(b.x + hx - inset, y1, b.z - hz + inset)
	var t11: Vector3 = Vector3(b.x + hx - inset, y1, b.z + hz - inset)
	var t01: Vector3 = Vector3(b.x - hx + inset, y1, b.z + hz - inset)
	var m00: Vector3 = Vector3(b.x - hx, y1 - inset, b.z - hz)
	var m10: Vector3 = Vector3(b.x + hx, y1 - inset, b.z - hz)
	var m11: Vector3 = Vector3(b.x + hx, y1 - inset, b.z + hz)
	var m01: Vector3 = Vector3(b.x - hx, y1 - inset, b.z + hz)
	var b00: Vector3 = Vector3(b.x - hx, y0, b.z - hz)
	var b10: Vector3 = Vector3(b.x + hx, y0, b.z - hz)
	var b11: Vector3 = Vector3(b.x + hx, y0, b.z + hz)
	var b01: Vector3 = Vector3(b.x - hx, y0, b.z + hz)
	_quad(t00, t10, t11, t01, top)
	# bevel ring
	_quad(t00, m00, m10, t10, top)
	_quad(t10, m10, m11, t11, top)
	_quad(t11, m11, m01, t01, top)
	_quad(t01, m01, m00, t00, top)
	# sides
	_quad(m00, b00, b10, m10, side)
	_quad(m10, b10, b11, m11, side)
	_quad(m11, b11, b01, m01, side)
	_quad(m01, b01, b00, m00, side)


func _grass_swatch(t: Vector2i) -> String:
	var n: float = _noise.get_noise_2d(float(t.x), float(t.y))
	if n > 0.28:
		return "grass_light:2"
	if n < -0.3:
		return "grass_mid:2"
	return "grass_mid"


func _sand_swatch(a: Vector3, b: Vector3, c: Vector3) -> String:
	var y: float = (a.y + b.y + c.y) / 3.0
	if y > SEA_LEVEL + 0.07:
		return "sand_light"
	if y > SEA_LEVEL - 0.25:
		return "sand_dark"
	return "sand_dark:2"


## Quad a-b-c-d, counter-clockwise seen from the side it faces.
func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, swatch: String) -> void:
	_tri(a, b, c, swatch)
	_tri(a, c, d, swatch)


func _tri(a: Vector3, b: Vector3, c: Vector3, swatch: String) -> void:
	var uv: Vector2 = Palette.uv_ref(swatch)
	# Godot front faces are clockwise; quads here are clockwise seen from the
	# side they face (from above for tops).
	for p: Vector3 in [a, b, c]:
		_st.set_uv(uv)
		_st.add_vertex(p)
