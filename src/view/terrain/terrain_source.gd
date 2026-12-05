@abstract
class_name TerrainSource
extends RefCounted
## Read-only terrain for the view layer: the map size and each tile's kind.
##
## TerrainView draws whatever source it's given, so the real map can replace
## the placeholder without touching the view:
## - Now: StubTerrainSource, a generated placeholder island.
## - After M0-05: a small adapter over the sim's WorldGrid that maps its
##   terrain values to Kind (see the M0-06 card notes).
##
## Tile (x, y) covers world X in [x, x + 1) and world Z in [y, y + 1).

## Terrain kinds the view can draw (TECH §4.1). The values index lookup
## tables, so append new kinds at the end and never reorder them.
enum Kind { SEA, SHALLOW, SAND, LAND, ROCK, ROAD }

## Number of values in Kind.
const KIND_COUNT: int = 6


## Map size in tiles.
@abstract func get_size() -> Vector2i


## Kind of tile (x, y), one of the Kind values. Only called for tiles on the map.
@abstract func get_terrain(x: int, y: int) -> int


## True when tile (x, y) lies on the map.
func has_tile(x: int, y: int) -> bool:
	var map_size: Vector2i = get_size()
	return x >= 0 and y >= 0 and x < map_size.x and y < map_size.y


## True for kinds drawn as water (they sit lower than the land).
static func is_water(kind: int) -> bool:
	return kind == Kind.SEA or kind == Kind.SHALLOW
