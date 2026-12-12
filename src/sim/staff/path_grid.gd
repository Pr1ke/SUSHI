class_name PathGrid
extends RefCounted
## One map's walkability for staff (M1-06, design M1-06 §2). Built on
## [AStarGrid2D]: a tile is walkable when its building-layer occupant is a door,
## or when nothing occupies the building layer and its terrain is sand, land, road
## or floor. sea, shallow, rock and wall block; the ground, pipe and belt layers
## never block.
##
## Not saved: always rebuilt from the world grid (see [method build]). Structure
## events update it incrementally ([method on_structure_placed],
## [method on_structure_removed]) without counting as a full build.

## Terrains a tile may be walked on (index into [constant WorldGrid.TERRAIN_NAMES]).
const WALKABLE_TERRAIN: Array[StringName] = [&"sand", &"land", &"road", &"floor"]
## A path cache larger than this is dropped (any change clears it anyway).
const MAX_CACHED_PATHS: int = 512
## [constant PathGrid.snap_start] looks this far (Chebyshev) from an unwalkable cell.
const SNAP_RADIUS: int = 2

## The map this grid belongs to.
var map_id: StringName = &""
## The map's size in tiles.
var size: Vector2i = Vector2i.ZERO
## How many times the whole grid was built (1 after [method build]; incremental
## updates don't count).
var full_builds: int = 0

var _astar: AStarGrid2D
## Building-layer structure id → the rect it covers, so removal knows what to free.
var _blockers: Dictionary[int, Rect2i] = {}
## (from.x, from.y, to.x, to.y) → path; cleared on any change.
var _cache: Dictionary[Vector4i, Array] = {}


## Builds the walkability grid of [param map_id] from the world's current state.
## Null when the world has no such map.
static func build(world: SimWorld, map_id: StringName) -> PathGrid:
	var grid_map: WorldGrid = world.map(map_id)
	if grid_map == null:
		return null
	var g: PathGrid = PathGrid.new()
	g.map_id = map_id
	g.size = grid_map.size
	g._astar = AStarGrid2D.new()
	g._astar.region = Rect2i(Vector2i.ZERO, grid_map.size)
	g._astar.cell_size = Vector2.ONE
	g._astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	g._astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	g._astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	g._astar.update()                                      # resets everything to walkable
	var walkable_terrain: Array[int] = []
	for name: StringName in WALKABLE_TERRAIN:
		walkable_terrain.append(WorldGrid.TERRAIN_NAMES.find(name))
	for x: int in grid_map.size.x:
		for y: int in grid_map.size.y:
			if not walkable_terrain.has(grid_map.terrain_at(x, y)):
				g._astar.set_point_solid(Vector2i(x, y), true)
	for s: PlacedStructure in grid_map.structures():
		if s.layer != WorldGrid.Layer.BUILDING:
			continue
		var def: BuildingDef = world.content.building(s.def_id)
		var rect: Rect2i = s.rect()
		if def != null and def.kind == &"door":
			for cell: Vector2i in _cells_of(rect):
				g._astar.set_point_solid(cell, false)      # a door is walkable
		else:
			for cell: Vector2i in _cells_of(rect):
				g._astar.set_point_solid(cell, true)
			g._blockers[s.id] = rect
	g.full_builds = 1
	return g


## True when the terrain [param terrain] (a [constant WorldGrid.TERRAIN_NAMES] index)
## can be walked on.
static func terrain_walkable(terrain: int) -> bool:
	if terrain < 0 or terrain >= WorldGrid.TERRAIN_NAMES.size():
		return false
	return WALKABLE_TERRAIN.has(WorldGrid.TERRAIN_NAMES[terrain])


## True when a staff member may stand on [param cell]; false out of bounds.
func is_walkable(cell: Vector2i) -> bool:
	if not _astar.is_in_boundsv(cell):
		return false
	return not _astar.is_point_solid(cell)


## Records [param structure_id] as a blocker (unless it is a door or not on the
## building layer) and makes its rect walkable. Ignores unknown ids.
func on_structure_placed(world: SimWorld, structure_id: int) -> void:
	var grid_map: WorldGrid = world.map(map_id)
	if grid_map == null:
		return
	var s: PlacedStructure = grid_map.structure(structure_id)
	if s == null or s.layer != WorldGrid.Layer.BUILDING:
		return
	_cache.clear()
	var def: BuildingDef = world.content.building(s.def_id)
	var rect: Rect2i = s.rect()
	for cell: Vector2i in _cells_of(rect):
		var solid: bool = not (def != null and def.kind == &"door")
		_astar.set_point_solid(cell, solid)
	if def != null and def.kind == &"door":
		_blockers.erase(structure_id)
	else:
		_blockers[structure_id] = rect


## Frees the rect [param structure_id] blocked (if this grid recorded it) and makes
## each of its cells walkable again where the terrain allows. Unknown ids are ignored.
func on_structure_removed(world: SimWorld, structure_id: int) -> void:
	var rect: Rect2i = _blockers.get(structure_id, Rect2i())
	if rect.size == Vector2i.ZERO:
		return
	_blockers.erase(structure_id)
	_cache.clear()
	var grid_map: WorldGrid = world.map(map_id)
	for cell: Vector2i in _cells_of(rect):
		var terrain: int = grid_map.terrain_at(cell.x, cell.y) if grid_map != null else -1
		_astar.set_point_solid(cell, not terrain_walkable(terrain))


## The cells from [param from] to [param to], both ends included, or [] when there
## is no path. [from] == [to] gives [from]. Cached answers are copied.
func find_path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	if not is_walkable(from) or not is_walkable(to):
		return []
	if from == to:
		return [from]
	var key: Vector4i = Vector4i(from.x, from.y, to.x, to.y)
	if _cache.has(key):
		var out: Array[Vector2i] = []
		for cell: Vector2i in _cache[key]:
			out.append(cell)
		return out
	var path: Array[Vector2i] = []
	for cell: Vector2i in _astar.get_id_path(from, to):
		path.append(cell)
	if path.is_empty():
		return []
	if _cache.size() >= MAX_CACHED_PATHS:
		_cache.clear()
	_cache[key] = path.duplicate()
	var out: Array[Vector2i] = []
	for cell: Vector2i in path:
		out.append(cell)
	return out


## [param cell] when walkable, else the nearest walkable cell within Chebyshev
## distance [constant SNAP_RADIUS] (ties by distance, then y, then x), or
## Vector2i(-1, -1) when none is walkable.
func snap_start(cell: Vector2i) -> Vector2i:
	if is_walkable(cell):
		return cell
	var best: Vector2i = Vector2i(-1, -1)
	var best_distance: int = SNAP_RADIUS + 1
	for dy: int in range(-SNAP_RADIUS, SNAP_RADIUS + 1):
		for dx: int in range(-SNAP_RADIUS, SNAP_RADIUS + 1):
			var candidate: Vector2i = cell + Vector2i(dx, dy)
			if not is_walkable(candidate):
				continue
			var distance: int = maxi(absi(dx), absi(dy))
			if distance < best_distance or (distance == best_distance
					and (candidate.y < best.y or (candidate.y == best.y and candidate.x < best.x))):
				best_distance = distance
				best = candidate
	return best


## The walkable tiles 4-adjacent to [param rect] (directly above, below, left or
## right of a footprint tile; no corners, staff stand face-on to what they work on)
## and outside it, sorted by
## Manhattan distance to [param from], then y, then x.
func work_tiles(rect: Rect2i, from: Vector2i) -> Array[Vector2i]:
	var inside: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in _cells_of(rect):
		inside[cell] = true
	var seen: Dictionary[Vector2i, bool] = {}
	var tiles: Array[Vector2i] = []
	for cell: Vector2i in _cells_of(rect):
		for neighbour: Vector2i in [cell + Vector2i(1, 0), cell + Vector2i(-1, 0),
				cell + Vector2i(0, 1), cell + Vector2i(0, -1)]:
			if inside.has(neighbour) or seen.has(neighbour):
				continue
			seen[neighbour] = true
			if is_walkable(neighbour):
				tiles.append(neighbour)
	tiles.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da: int = absi(a.x - from.x) + absi(a.y - from.y)
		var db: int = absi(b.x - from.x) + absi(b.y - from.y)
		if da != db:
			return da < db
		if a.y != b.y:
			return a.y < b.y
		return a.x < b.x)
	return tiles


## Snaps [param from], tries the first [param max_tries] goals in order, and
## returns the first non-empty path (starting at the snapped cell); [] if none.
func reachable_goal(from: Vector2i, goals: Array[Vector2i], max_tries: int = 4) -> Array[Vector2i]:
	var start: Vector2i = snap_start(from)
	if start.x < 0:
		return []
	for i: int in mini(max_tries, goals.size()):
		var path: Array[Vector2i] = find_path(start, goals[i])
		if not path.is_empty():
			return path
	return []


## The cells of [param rect] (inclusive), in row-major order.
static func _cells_of(rect: Rect2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for x: int in range(rect.position.x, rect.position.x + rect.size.x):
		for y: int in range(rect.position.y, rect.position.y + rect.size.y):
			cells.append(Vector2i(x, y))
	return cells
