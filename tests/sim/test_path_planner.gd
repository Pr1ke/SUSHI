extends GutTest
## M1-06: PathPlanner. The per-tick cap, cache hits counting, re-requesting in
## place, failed results, structure events reaching a built grid, and a queue
## round trip that serves identically.

var world: SimWorld
var planner: PathPlanner


func before_each() -> void:
	world = GridTestSupport.small_world()
	planner = PathPlanner.new()


func _queue_requests(count: int) -> void:
	for i: int in range(1, count + 1):
		planner.request(i, GridTestSupport.MAP, Vector2i(8, 8), [Vector2i(9, 9)])


func test_serve_respects_the_cap() -> void:
	_queue_requests(30)
	assert_eq(planner.queue_size(), 30)
	planner.serve(world, 20)
	assert_eq(planner.served_last_tick, 20)
	assert_eq(planner.queue_size(), 10)
	for i: int in range(1, 21):
		assert_not_null(planner.take_result(i), "requester %d has no result" % i)
	for i: int in range(21, 31):
		assert_null(planner.take_result(i), "requester %d was served too early" % i)
	planner.serve(world, 20)
	assert_eq(planner.served_last_tick, 10)
	assert_eq(planner.queue_size(), 0)


func test_cache_hits_still_count() -> void:
	for i: int in range(1, 31):
		planner.request(i, GridTestSupport.MAP, Vector2i(8, 8), [Vector2i(9, 9)])
	planner.serve(world, 20)
	assert_eq(planner.served_last_tick, 20)
	assert_eq(planner.queue_size(), 10)
	assert_not_null(planner.take_result(1).cells)
	planner.serve(world, 20)
	assert_eq(planner.served_last_tick, 10)
	assert_eq(planner.queue_size(), 0)


func test_rerequest_keeps_the_queue_position() -> void:
	planner.request(1, GridTestSupport.MAP, Vector2i(8, 8), [Vector2i(9, 9)])
	planner.request(2, GridTestSupport.MAP, Vector2i(8, 8), [Vector2i(9, 9)])
	planner.request(3, GridTestSupport.MAP, Vector2i(8, 8), [Vector2i(9, 9)])
	planner.request(1, GridTestSupport.MAP, Vector2i(8, 8), [Vector2i(7, 9)])   # replaces in place
	planner.serve(world, 1)
	var result: PathResult = planner.take_result(1)
	assert_not_null(result)
	assert_true(result.ok)
	assert_eq(result.goal(), Vector2i(7, 9))
	assert_eq(planner.queue_size(), 2)
	assert_true(planner.is_queued(2))


func test_unreachable_is_a_failed_result() -> void:
	planner.request(1, GridTestSupport.MAP, Vector2i(8, 8), [Vector2i(0, 0)])  # shallow water
	planner.serve(world, 1)
	var result: PathResult = planner.take_result(1)
	assert_not_null(result)
	assert_false(result.ok)
	assert_true(result.cells.is_empty())
	assert_eq(result.goal(), Vector2i(-1, -1))


func test_apply_events_updates_a_built_grid() -> void:
	var g: PathGrid = planner.grid(world, GridTestSupport.MAP)
	assert_not_null(g)
	var cmd: PlaceStructureCommand = PlaceStructureCommand.new(GridTestSupport.MAP, &"storage_shelf", Vector2i(4, 4))
	assert_eq(GridTestSupport.run(world, cmd), "")
	planner.apply_events(world)
	assert_false(planner.grid(world, GridTestSupport.MAP).is_walkable(Vector2i(4, 4)))
	assert_false(g.is_walkable(Vector2i(5, 4)))


func test_queue_round_trip_is_deterministic() -> void:
	planner.request(1, GridTestSupport.MAP, Vector2i(8, 8), [Vector2i(9, 9)])
	planner.request(2, GridTestSupport.MAP, Vector2i(4, 2), [Vector2i(6, 2)])
	planner.request(3, GridTestSupport.MAP, Vector2i(8, 8), [Vector2i(0, 0)])
	planner.request(4, GridTestSupport.MAP, Vector2i(2, 0), [Vector2i(8, 8), Vector2i(0, 0)])
	planner.request(5, GridTestSupport.MAP, Vector2i(12, 12), [Vector2i(13, 13)])
	var other: SimWorld = GridTestSupport.small_world()
	var restored: PathPlanner = PathPlanner.from_dict(planner.to_dict())
	assert_eq(restored.queue_size(), 5)
	planner.serve(world, 5)
	restored.serve(other, 5)
	for i: int in range(1, 6):
		var a: PathResult = planner.take_result(i)
		var b: PathResult = restored.take_result(i)
		assert_not_null(a)
		assert_not_null(b)
		assert_eq(a.ok, b.ok)
		assert_eq(a.cells.size(), b.cells.size())
		for j: int in range(0, a.cells.size()):
			assert_eq(a.cells[j], b.cells[j])
