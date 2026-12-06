class_name WorldGridTerrainSource
extends TerrainSource
## The terrain of one sim map ([WorldGrid]) for [TerrainView] (M0-05).
## [codeblock]
## world_view.set_terrain_source(WorldGridTerrainSource.new(SimDriver.world, &"farm"))
## [/codeblock]
## It reads the grid live, so terrain changes show after
## [method TerrainView.mark_tile_dirty]. Build a new one when the world is
## replaced ([signal SimDriver.world_changed]). A missing map reads as an empty
## 0 × 0 source.

## [enum WorldGrid.Terrain] value → [enum TerrainSource.Kind]. Interior floor and
## wall have no view kind yet (M1-09 adds them): they draw as land and rock.
const KIND_OF_TERRAIN: Array[int] = [
	TerrainSource.Kind.SEA, TerrainSource.Kind.SHALLOW, TerrainSource.Kind.SAND, TerrainSource.Kind.LAND,
	TerrainSource.Kind.ROCK, TerrainSource.Kind.ROAD, TerrainSource.Kind.LAND, TerrainSource.Kind.ROCK,
]

## The map shown.
var map_id: StringName = &""
## The grid read, or null when the world has no such map.
var grid: WorldGrid = null


## A source over map [param p_map_id] of [param world].
func _init(world: SimWorld = null, p_map_id: StringName = &"farm") -> void:
	map_id = p_map_id
	if world != null:
		grid = world.map(p_map_id)


## Map size in tiles.
func get_size() -> Vector2i:
	return grid.size if grid != null else Vector2i.ZERO


## Kind of tile (x, y).
func get_terrain(x: int, y: int) -> int:
	var terrain: int = grid.terrain_at(x, y)
	return KIND_OF_TERRAIN[terrain] if terrain < KIND_OF_TERRAIN.size() else TerrainSource.Kind.LAND
