class_name WaterLink
extends RefCounted
## PLACEHOLDER water supply for containers until M2-01's water networks (TECH §4.2).
##
## [b]Rule.[/b] A tank is [i]connected[/i] when a water source (a building of
## kind [code]water_source[/code]: well pump, sea intake) touches its footprint
## edge, or when a run of pipe tiles (4-neighbour steps on the pipe layer)
## starting next to the tank reaches a tile next to a source. Pipes don't pass
## through other buildings, and supply capacity is ignored (one sea intake feeds
## any number of tanks).
## [br]A connected tank draws [member BuildingDef.draw_lpm] of the sources' water:
## temperature and clarity are the supply-weighted ([member BuildingDef.supply_lpm])
## averages; the water type is the sources' type, or [code]brackish[/code] when
## fresh and salt sources mix. A source without a fixed temperature (the sea
## intake) delivers [member LivestockTuning.sea_temp_c]; clarity is
## [member LivestockTuning.sea_clarity] for salt sources and
## [member LivestockTuning.well_clarity] for fresh ones; oxygen is
## [member LivestockTuning.source_oxygen]; nutrients and pathogens are 0.
## [br]An unconnected tank has no flow: [LivestockModel] lets its water drift toward
## bad water (warm, low oxygen, waste building up).

const _NEIGHBOURS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


## Recomputes [param tank]'s [member TankState.connected], [member TankState.source_ids]
## and [member TankState.source] from the grid of the structure [param s].
static func refresh(world: SimWorld, grid: WorldGrid, s: PlacedStructure, tank: TankState) -> void:
	tank.source_ids = sources_of(world, grid, s.rect())
	tank.connected = not tank.source_ids.is_empty()
	tank.source = supply_of(world, grid, tank.source_ids)


## Entity ids (ascending) of the water sources reaching the footprint [param rect].
static func sources_of(world: SimWorld, grid: WorldGrid, rect: Rect2i) -> Array[int]:
	var found: Dictionary[int, bool] = {}
	var visited: Dictionary[Vector2i, bool] = {}
	var queue: Array[Vector2i] = []
	for tile: Vector2i in _edge_tiles(rect):
		if not grid.in_bounds(tile.x, tile.y):
			continue
		_note_source(world, grid, tile, found)
		if grid.occupant(WorldGrid.Layer.PIPE, tile.x, tile.y) != EntityStore.NONE and not visited.has(tile):
			visited[tile] = true
			queue.append(tile)
	var head: int = 0
	while head < queue.size():
		var at: Vector2i = queue[head]
		head += 1
		for step: Vector2i in _NEIGHBOURS:
			var next: Vector2i = at + step
			if not grid.in_bounds(next.x, next.y) or rect.has_point(next):
				continue
			_note_source(world, grid, next, found)
			if not visited.has(next) and grid.occupant(WorldGrid.Layer.PIPE, next.x, next.y) != EntityStore.NONE:
				visited[next] = true
				queue.append(next)
	var ids: Array[int] = []
	ids.assign(found.keys())
	ids.sort()
	return ids


## The water [param source_ids] deliver together (see the class notes). An empty
## list gives clean sea water.
static func supply_of(world: SimWorld, grid: WorldGrid, source_ids: Array[int]) -> TankWater:
	var tuning: LivestockTuning = world.content.balance().livestock
	var w: TankWater = TankWater.clean_sea(tuning)
	var total: float = 0.0
	var temp_sum: float = 0.0
	var clarity_sum: float = 0.0
	var types: Array[StringName] = []
	for id: int in source_ids:
		var s: PlacedStructure = grid.structure(id)
		var def: BuildingDef = world.content.building(s.def_id) if s != null else null
		if def == null:
			continue
		var flow: float = maxf(def.supply_lpm, 0.0001)
		var temp: float = tuning.sea_temp_c if is_nan(def.water_temp_c) else def.water_temp_c
		var clarity: float = tuning.sea_clarity if def.water == &"salt" else tuning.well_clarity
		total += flow
		temp_sum += temp * flow
		clarity_sum += clarity * flow
		if not types.has(def.water):
			types.append(def.water)
	if total <= 0.0:
		return w
	w.temp_c = temp_sum / total
	w.clarity = clarity_sum / total
	w.salinity = types[0] if types.size() == 1 else &"brackish"
	return w


static func _note_source(world: SimWorld, grid: WorldGrid, tile: Vector2i, found: Dictionary[int, bool]) -> void:
	var id: int = grid.occupant(WorldGrid.Layer.BUILDING, tile.x, tile.y)
	if id == EntityStore.NONE or found.has(id):
		return
	var s: PlacedStructure = grid.structure(id)
	var def: BuildingDef = world.content.building(s.def_id) if s != null else null
	if def != null and def.kind == &"water_source":
		found[id] = true


## The tiles just outside [param rect] that share an edge with it.
static func _edge_tiles(rect: Rect2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for x: int in range(rect.position.x, rect.end.x):
		out.append(Vector2i(x, rect.position.y - 1))
		out.append(Vector2i(x, rect.end.y))
	for y: int in range(rect.position.y, rect.end.y):
		out.append(Vector2i(rect.position.x - 1, y))
		out.append(Vector2i(rect.end.x, y))
	return out
