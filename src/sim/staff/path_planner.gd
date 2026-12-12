class_name PathPlanner
extends RefCounted
## Per-map [PathGrid]s plus a queue of [PathRequest]s (M1-06, design M1-06 §2).
## Not a SimSystem: the job system owns one. Requests are served FIFO, at most
## [member StaffTuning.path_requests_per_tick] per call to [method serve], so a
## burst of requests never stalls a tick. Not saved itself beyond its queue:
## grids are rebuilt from the world, results live one tick only.

## Map id → its grid, built on first use.
var _grids: Dictionary[StringName, PathGrid] = {}
## Queued requests, in FIFO order.
var _queue: Array[PathRequest] = []
## Requester id → the answer of the latest serve() that served them.
var _results: Dictionary[int, PathResult] = {}
## Requests served in the latest [method serve] call (cache hits count too, so a
## cache never changes behaviour).
var served_last_tick: int = 0


## The grid of [param map_id], built the first time; null for an unknown map.
func grid(world: SimWorld, map_id: StringName) -> PathGrid:
	if not _grids.has(map_id):
		var built: PathGrid = PathGrid.build(world, map_id)
		if built == null:
			return null
		_grids[map_id] = built
	return _grids[map_id]


## Feeds structure_placed and structure_removed events of [param world] into the
## grids already built (other maps are ignored; unbuilt maps need no update).
func apply_events(world: SimWorld) -> void:
	for e: SimEvent in world.events.items():
		if e.type != &"structure_placed" and e.type != &"structure_removed":
			continue
		var map_id: StringName = DataRead.as_string_name(e.data.get("map"))
		if not _grids.has(map_id):
			continue
		var id: int = e.entity
		if e.type == &"structure_placed":
			_grids[map_id].on_structure_placed(world, id)
		else:
			_grids[map_id].on_structure_removed(world, id)


## Queues a request. A queued request of the same requester is replaced in place
## (keeping its queue position); otherwise the request is appended.
func request(requester: int, map_id: StringName, from: Vector2i, goals: Array[Vector2i]) -> void:
	for i: int in _queue.size():
		if _queue[i].requester == requester:
			var existing: PathRequest = _queue[i]
			existing.map_id = map_id
			existing.from = from
			existing.goals = goals
			return
	var r: PathRequest = PathRequest.new()
	r.requester = requester
	r.map_id = map_id
	r.from = from
	r.goals = goals
	_queue.append(r)


## Drops [param requester]'s queued request, if any.
func cancel(requester: int) -> void:
	var i: int = 0
	while i < _queue.size():
		if _queue[i].requester == requester:
			_queue.remove_at(i)
		else:
			i += 1


## True when [param requester] has a queued request.
func is_queued(requester: int) -> bool:
	for r: PathRequest in _queue:
		if r.requester == requester:
			return true
	return false


## Clears the previous results, then serves at most [param cap] queued requests
## from the front. Each gets a [PathResult] with [method PathGrid.reachable_goal]
## cells (ok = false, cells empty, when nothing was found).
func serve(world: SimWorld, cap: int) -> void:
	_results.clear()
	var served: int = 0
	while served < cap and not _queue.is_empty():
		var r: PathRequest = _queue.pop_front()
		var g: PathGrid = grid(world, r.map_id)
		var result: PathResult = PathResult.new()
		result.requester = r.requester
		if g != null:
			result.cells = g.reachable_goal(r.from, r.goals)
		result.ok = not result.cells.is_empty()
		_results[r.requester] = result
		served += 1
	served_last_tick = served


## The result of [param requester] from the latest [method serve], removed, or null.
func take_result(requester: int) -> PathResult:
	var result: PathResult = _results.get(requester, null)
	_results.erase(requester)
	return result


## The number of queued requests.
func queue_size() -> int:
	return _queue.size()


## The queue as a save dict (grids and results are not saved).
func to_dict() -> Dictionary:
	var queue: Array = []
	for r: PathRequest in _queue:
		queue.append(r.to_dict())
	return {"queue": queue}


## Rebuilds a planner from [method to_dict] (an empty queue works).
static func from_dict(data: Dictionary) -> PathPlanner:
	var p: PathPlanner = PathPlanner.new()
	for entry: Variant in DataRead.as_array(data.get("queue")):
		var r: PathRequest = PathRequest.from_dict(DataRead.as_dict(entry))
		p._queue.append(r)
	return p
