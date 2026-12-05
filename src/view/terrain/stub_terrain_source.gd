class_name StubTerrainSource
extends TerrainSource
## A generated placeholder island so the view has something to draw before
## M0-05's WorldGrid exists. Swap it out with TerrainView.set_source().
##
## Layout (256 × 256 tiles, x runs east, y runs south), loosely after GDD §7:
## - Sea and shallows along the west side, behind a wavy sand beach.
## - The farmyard at Grandma's place near the coast (FARMYARD), inside the
##   64 × 64 starting area.
## - A 2-tile road from the farmyard east to a junction, south to the town
##   (TOWN), north to the hills (HILLS) and east into the lowland fields.
## - A small street grid in the town.
## - Rocks: clusters in the hills, rare boulders elsewhere, outcrops on the beach.
##
## Deterministic: built from TileNoise, never from the global RNG.

## Size of the placeholder map, GDD §7.
const MAP_SIZE: Vector2i = Vector2i(256, 256)
## Grandma's place: the farmyard in the starting area.
const FARMYARD: Vector2i = Vector2i(72, 118)
## Centre of the town (restaurant lots, market).
const TOWN: Vector2i = Vector2i(98, 218)
## Centre of the rocky hills.
const HILLS: Vector2i = Vector2i(200, 52)
## Road polylines; each pair of points is an axis-aligned segment, 2 tiles wide.
const ROADS: Array[PackedInt32Array] = [
	# Farmyard -> junction -> south to the town's main street.
	[64, 118, 124, 118, 124, 206, 70, 206],
	# Junction -> north and east to the hills.
	[124, 118, 124, 64, 204, 64],
	# Junction -> east into the lowland fields.
	[124, 162, 220, 162],
	# Town street grid.
	[86, 206, 86, 238], [108, 206, 108, 238], [70, 230, 124, 230],
]
## Half-sizes of the areas kept free of rocks around the farmyard and the town.
const FARMYARD_CLEAR: int = 18
const TOWN_CLEAR: int = 30

const _SALT_ROCK: int = 11
const _SALT_OUTCROP: int = 23

var _tiles: PackedByteArray = PackedByteArray()


func _init() -> void:
	_tiles = _generate()


## Map size in tiles (always MAP_SIZE).
func get_size() -> Vector2i:
	return MAP_SIZE


## Kind of tile (x, y).
func get_terrain(x: int, y: int) -> int:
	return _tiles[y * MAP_SIZE.x + x]


## X of the waterline in row `y`: tiles west of it are water.
static func coast_x(y: int) -> float:
	var fy: float = float(y)
	return 44.0 + 7.0 * sin(fy * 0.045) + 4.0 * sin(fy * 0.13 + 1.7) + 1.5 * sin(fy * 0.31 + 0.4)


func _generate() -> PackedByteArray:
	var tiles: PackedByteArray = PackedByteArray()
	tiles.resize(MAP_SIZE.x * MAP_SIZE.y)
	for y: int in MAP_SIZE.y:
		var coast: float = coast_x(y)
		var shallow_width: float = 7.0 + 3.0 * sin(float(y) * 0.05 + 2.0)
		var sand_width: float = 6.0 + 2.0 * sin(float(y) * 0.07 + 0.5)
		for x: int in MAP_SIZE.x:
			var d: float = float(x) - coast
			var kind: int = Kind.LAND
			if d < -shallow_width:
				kind = Kind.SEA
			elif d < 0.0:
				kind = Kind.SHALLOW
			elif d < sand_width:
				kind = Kind.SAND
			tiles[y * MAP_SIZE.x + x] = _with_rocks(x, y, kind, d)
	for road: PackedInt32Array in ROADS:
		_draw_road(tiles, road)
	return tiles


func _with_rocks(x: int, y: int, kind: int, coast_dist: float) -> int:
	if _near(x, y, FARMYARD, FARMYARD_CLEAR) or _near(x, y, TOWN, TOWN_CLEAR):
		return kind
	if kind == Kind.LAND:
		# Rocks thicken toward the hills; elsewhere only the odd boulder.
		var hills: float = clampf(1.0 - Vector2(x - HILLS.x, y - HILLS.y).length() / 100.0, 0.0, 1.0)
		var threshold: float = lerpf(0.84, 0.58, hills)
		var n: float = 0.65 * TileNoise.value_noise(float(x), float(y), 7.0, _SALT_ROCK) \
				+ 0.35 * TileNoise.value_noise(float(x), float(y), 2.5, _SALT_ROCK + 1)
		if n > threshold:
			return Kind.ROCK
	elif kind == Kind.SAND or (kind == Kind.SHALLOW and coast_dist > -3.0):
		if TileNoise.value_noise(float(x), float(y), 3.0, _SALT_OUTCROP) > 0.84:
			return Kind.ROCK
	return kind


func _near(x: int, y: int, centre: Vector2i, radius: int) -> bool:
	return absi(x - centre.x) <= radius and absi(y - centre.y) <= radius


func _draw_road(tiles: PackedByteArray, points: PackedInt32Array) -> void:
	for i: int in range(0, points.size() - 2, 2):
		var x0: int = mini(points[i], points[i + 2])
		var x1: int = maxi(points[i], points[i + 2])
		var y0: int = mini(points[i + 1], points[i + 3])
		var y1: int = maxi(points[i + 1], points[i + 3])
		# One extra tile on the far side makes the road 2 tiles wide.
		for y: int in range(y0, y1 + 2):
			for x: int in range(x0, x1 + 2):
				if has_tile(x, y):
					tiles[y * MAP_SIZE.x + x] = Kind.ROAD
