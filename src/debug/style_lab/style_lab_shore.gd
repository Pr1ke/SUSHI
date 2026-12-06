class_name StyleLabShore
extends RefCounted
## Soft coastline for the style-lab terrain (G1 review: "the coastline is
## blocky"). Land tiles whose corner sticks out into the beach lose a
## triangle (a 45° cut), and beach tiles tucked into a land corner gain one,
## so one-tile coast steps read as diagonals instead of stairs. The cuts are
## half a tile, which keeps the grid readable (tiles stay whole for building).

## Length of a corner cut along each tile edge (m).
const CUT: float = 0.5
## Tile corner directions in polygon order: c00, c10, c11, c01.
const DIRS: Array[Vector2i] = [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1)]
## Neighbour across each tile edge (edge i runs from corner i to corner i+1).
const EDGE_NEIGHBOUR: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]

var _t: StyleLabTerrain


func _init(terrain: StyleLabTerrain) -> void:
	_t = terrain


## Emits a land tile's top face and its turf lips, with exposed corners cut.
func land_tile(t: Vector2i, top: String) -> void:
	var x0: float = float(t.x)
	var z0: float = float(t.y)
	var corners: Array[Vector2] = [Vector2(x0, z0), Vector2(x0 + 1.0, z0), Vector2(x0 + 1.0, z0 + 1.0),
			Vector2(x0, z0 + 1.0)]
	var pts: Array[Vector2] = []
	var lip: Array[bool] = []  # lip[i]: the segment pts[i] -> pts[i + 1] needs a lip
	for i: int in 4:
		var c: Vector2 = corners[i]
		var edge_open: bool = not _t.is_land(t + EDGE_NEIGHBOUR[i])
		if _cut_corner(t, DIRS[i]):
			var prev: Vector2 = corners[(i + 3) % 4]
			var next: Vector2 = corners[(i + 1) % 4]
			var a: Vector2 = c + (prev - c) * CUT
			var b: Vector2 = c + (next - c) * CUT
			pts.append(a)
			lip.append(true)
			pts.append(b)
			lip.append(edge_open)
			# Beach under the cut-away corner.
			_t.tri_up(_v3(c, StyleLabTerrain.SAND_TOP), _v3(a, StyleLabTerrain.SAND_TOP),
					_v3(b, StyleLabTerrain.SAND_TOP), "sand_light")
		else:
			pts.append(c)
			lip.append(edge_open)
	var center: Vector2 = Vector2(x0 + 0.5, z0 + 0.5)
	var y: float = StyleLabTerrain.GRASS_Y
	for i: int in pts.size():
		var p: Vector2 = pts[i]
		var q: Vector2 = pts[(i + 1) % pts.size()]
		_t.tri_up(_v3(center, y), _v3(p, y), _v3(q, y), top)
		if lip[i]:
			_lip(p, q, center)


## Emits the grass fillets in beach tiles that sit in a land corner.
func concave_fills(beach_tiles: Array[Vector2i]) -> void:
	var y: float = StyleLabTerrain.GRASS_Y
	for s: Vector2i in beach_tiles:
		for d: Vector2i in DIRS:
			if not (_t.is_land(s + Vector2i(d.x, 0)) and _t.is_land(s + Vector2i(0, d.y))):
				continue
			var k: Vector2 = Vector2(float(s.x) + (1.0 if d.x > 0 else 0.0), float(s.y) + (1.0 if d.y > 0 else 0.0))
			var p1: Vector2 = k + Vector2(-float(d.x) * CUT, 0.0)
			var p2: Vector2 = k + Vector2(0.0, -float(d.y) * CUT)
			_t.tri_up(_v3(k, y), _v3(p1, y), _v3(p2, y), "grass_mid")
			_lip(p1, p2, k)


## A corner is cut when both tiles beside it and the one diagonal to it are
## lower ground (beach or water).
func _cut_corner(t: Vector2i, d: Vector2i) -> bool:
	return not _t.is_land(t + Vector2i(d.x, 0)) and not _t.is_land(t + Vector2i(0, d.y)) \
			and not _t.is_land(t + d)


## Turf lip (grass edge over soil) along a–b, facing away from `inside`.
func _lip(a: Vector2, b: Vector2, inside: Vector2) -> void:
	var mid_pt: Vector2 = (a + b) * 0.5
	var out: Vector2 = mid_pt - inside
	var top: float = StyleLabTerrain.GRASS_Y
	var mid: float = top - 0.045
	var bottom: float = StyleLabTerrain.SAND_TOP - 0.02
	_t.wall(a, b, top, mid, out, "grass_dark")
	_t.wall(a, b, mid, bottom, out, "soil")


func _v3(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)
