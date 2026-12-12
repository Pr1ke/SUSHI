class_name CustomerWalk
extends RefCounted
## Walking of customer members (M1-10 design §5 step 1): each member moves along
## its path by walk_tiles_per_min × dt, like [StaffMovement.walk] but without the
## job parts. [method send_to] gives a member a path to a target tile, and
## [method send_any] picks the first reachable tile of a list.

## The member's cell from its position.
static func cell_of(c: Customer) -> Vector2i:
	return Vector2i(int(c.pos_curr.x), int(c.pos_curr.y))


## True when the member reached the end of its path.
static func arrived(c: Customer) -> bool:
	return c.path.is_empty() or c.path_index >= c.path.size()


## Walks [param budget] tiles along the member's path (the StaffMovement.walk
## budget loop): cell to cell, [member Customer.pos_prev] keeps the old
## pos_curr, [member Customer.facing] the step direction. A path cell that
## stopped being walkable clears the path.
static func walk(_world: SimWorld, grid: PathGrid, c: Customer, budget: float) -> void:
	# Every tick, moving or not: a member that stands still must not keep the
	# position of its last step in pos_prev, or the view's interpolation jitters.
	c.pos_prev = c.pos_curr
	if grid == null or c.path.is_empty() or c.path_index >= c.path.size():
		return
	while budget > 0.0 and c.path_index < c.path.size():
		var next: Vector2i = c.path[c.path_index]
		if not grid.is_walkable(next):
			c.path.clear()
			c.path_index = 0
			return
		var centre: Vector2 = Vector2(next) + Vector2(0.5, 0.5)
		var step: Vector2 = centre - c.pos_curr
		var distance: float = step.length()
		if distance <= budget:
			c.pos_curr = centre
			budget -= distance
			c.path_index += 1
			if step.length_squared() > 0.0:
				c.facing = step.normalized()
			continue
		c.pos_curr += step / distance * budget
		c.facing = step.normalized()
		budget = 0.0


## Sends [param member] to [param target]: a path from its cell when one
## exists, else it stands on the target at once (no silent losses; design §5).
## Returns the cell the member was sent to (the target when it is unreachable).
static func send_to(world: SimWorld, system: RestaurantSystem, member: Customer, map_id: StringName,
		target: Vector2i) -> Vector2i:
	var grid: PathGrid = system.path_grid(world, map_id)
	var from: Vector2i = cell_of(member)
	var path: Array[Vector2i] = grid.find_path(from, target) if grid != null else [] as Array[Vector2i]
	if path.is_empty():
		member.path.clear()
		member.path_index = 0
		member.pos_curr = Vector2(target) + Vector2(0.5, 0.5)
		member.pos_prev = member.pos_curr
		return target
	member.path = path
	member.path_index = mini(1, path.size())     # cells[0] is where the walk started
	return path[path.size() - 1]


## Sends [param member] to the first tile of [param tiles] it can reach, else
## teleports it onto the last tile. Returns the tile reached.
static func send_any(world: SimWorld, system: RestaurantSystem, member: Customer, map_id: StringName,
		tiles: Array[Vector2i]) -> Vector2i:
	var grid: PathGrid = system.path_grid(world, map_id)
	var from: Vector2i = cell_of(member)
	if grid != null:
		for tile: Vector2i in tiles:
			var path: Array[Vector2i] = grid.find_path(from, tile)
			if not path.is_empty():
				member.path = path
				member.path_index = mini(1, path.size())
				return tile
	var target: Vector2i = tiles[tiles.size() - 1]
	member.path.clear()
	member.path_index = 0
	member.pos_curr = Vector2(target) + Vector2(0.5, 0.5)
	member.pos_prev = member.pos_curr
	return target
