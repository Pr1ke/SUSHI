extends GutTest
## M1-06: PathGrid. Terrain walkability, A* paths around rocks without cutting
## corners, incremental updates when a building is placed or removed, start
## snapping, goal choice, the work-tile ring, and the shack door.

var world: SimWorld
var grid: PathGrid


func before_each() -> void:
	world = GridTestSupport.small_world()
	grid = PathGrid.build(world, GridTestSupport.MAP)


func test_terrain_walkability() -> void:
	assert_false(grid.is_walkable(Vector2i(0, 0)))        # shallow
	assert_true(grid.is_walkable(Vector2i(2, 0)))         # sand
	assert_true(grid.is_walkable(Vector2i(8, 8)))         # land
	assert_false(grid.is_walkable(Vector2i(5, 2)))        # rock
	assert_true(grid.is_walkable(Vector2i(5, 7)))         # road
	assert_false(grid.is_walkable(Vector2i(-1, 0)))       # out of bounds
	assert_eq(grid.full_builds, 1)


func test_paths_go_around_rocks_without_cutting_corners() -> void:
	var path: Array[Vector2i] = grid.find_path(Vector2i(4, 2), Vector2i(6, 2))
	assert_false(path.is_empty())
	assert_false(path.has(Vector2i(5, 2)))                # the rock
	for i: int in range(1, path.size()):
		var step: Vector2i = path[i] - path[i - 1]
		assert_true(absi(step.x) <= 1 and absi(step.y) <= 1)
		if step.x != 0 and step.y != 0:
			# diagonal: both orthogonal neighbours must be walkable
			assert_true(grid.is_walkable(path[i - 1] + Vector2i(step.x, 0)))
			assert_true(grid.is_walkable(path[i - 1] + Vector2i(0, step.y)))


func test_a_placed_building_blocks_and_removal_frees_it() -> void:
	var cmd: PlaceStructureCommand = PlaceStructureCommand.new(GridTestSupport.MAP, &"storage_shelf", Vector2i(4, 4))
	assert_eq(GridTestSupport.run(world, cmd), "")
	grid.on_structure_placed(world, cmd.placed_id)
	assert_false(grid.is_walkable(Vector2i(4, 4)))
	assert_false(grid.is_walkable(Vector2i(5, 4)))
	assert_eq(GridTestSupport.run(world, RemoveStructureCommand.new(GridTestSupport.MAP, cmd.placed_id)), "")
	grid.on_structure_removed(world, cmd.placed_id)
	assert_true(grid.is_walkable(Vector2i(4, 4)))
	assert_true(grid.is_walkable(Vector2i(5, 4)))
	assert_eq(grid.full_builds, 1)


func test_find_path_after_a_change_uses_the_new_layout() -> void:
	var before: Array[Vector2i] = grid.find_path(Vector2i(3, 4), Vector2i(7, 4))
	assert_false(before.is_empty())                       # fills the cache
	var grid_map: WorldGrid = world.map(GridTestSupport.MAP)
	var shelf_cells: Dictionary[Vector2i, bool] = {}
	for i: int in 3:
		var cmd: PlaceStructureCommand = PlaceStructureCommand.new(GridTestSupport.MAP, &"storage_shelf", Vector2i(4, 3 + i))
		assert_eq(GridTestSupport.run(world, cmd), "")
		grid.on_structure_placed(world, cmd.placed_id)
		var rect: Rect2i = grid_map.structure(cmd.placed_id).rect()
		for x: int in range(rect.position.x, rect.position.x + rect.size.x):
			for y: int in range(rect.position.y, rect.position.y + rect.size.y):
				shelf_cells[Vector2i(x, y)] = true
	var path: Array[Vector2i] = grid.find_path(Vector2i(3, 4), Vector2i(7, 4))
	assert_false(path.is_empty())
	for cell: Vector2i in path:
		assert_false(shelf_cells.has(cell), "path goes through shelf cell %s" % str(cell))


func test_snap_start_and_reachable_goal() -> void:
	var snapped: Vector2i = grid.snap_start(Vector2i(5, 2))
	assert_true(grid.is_walkable(snapped))
	assert_true(absi(snapped.x - 5) <= 1 and absi(snapped.y - 2) <= 1)
	var goals: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 1), Vector2i(6, 2)]
	var path: Array[Vector2i] = grid.reachable_goal(Vector2i(4, 2), goals)
	assert_false(path.is_empty())
	assert_eq(path[path.size() - 1], Vector2i(6, 2))
	var unreachable: Array[Vector2i] = [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1), Vector2i(6, 2)]
	assert_true(grid.reachable_goal(Vector2i(4, 2), unreachable).is_empty())   # only 4 tried
	assert_false(grid.reachable_goal(Vector2i(4, 2), unreachable, 5).is_empty())  # the 5th works


func test_work_tiles_ring_a_shelf() -> void:
	var rect: Rect2i = Rect2i(4, 4, 2, 1)
	var ring: Array[Vector2i] = grid.work_tiles(rect, Vector2i(8, 4))
	assert_eq(ring.size(), 10)                            # the ring of 4- and diagonal neighbours
	assert_eq(ring, [Vector2i(6, 4), Vector2i(6, 3), Vector2i(6, 5), Vector2i(5, 3), Vector2i(5, 5),
			Vector2i(4, 3), Vector2i(3, 4), Vector2i(4, 5), Vector2i(3, 3), Vector2i(3, 5)])


func test_the_shack_door_is_walkable_and_its_walls_are_not() -> void:
	var real: SimWorld = NewGame.create_world(3)
	var shack: PathGrid = PathGrid.build(real, NewGame.SHACK)
	assert_true(shack.is_walkable(Vector2i(12, 11)))     # the door
	assert_false(shack.is_walkable(Vector2i(11, 11)))    # wall
	assert_false(shack.is_walkable(Vector2i(13, 11)))    # wall
	assert_true(shack.is_walkable(Vector2i(12, 10)))     # floor inside
	assert_false(shack.find_path(Vector2i(12, 10), Vector2i(12, 11)).is_empty())
