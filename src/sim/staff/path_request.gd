class_name PathRequest
extends RefCounted
## One queued request for a path (M1-06): [param requester] wants to walk on
## [member map_id] from [member from] to one of [member goals]. Saved with
## [method to_dict] / [method from_dict] by [PathPlanner].

## The entity id of the requester (a staff member); 0 is never used.
var requester: int = 0
## The map the path must lie on.
var map_id: StringName = &""
## The start tile (snapped by [method PathGrid.reachable_goal] when served).
var from: Vector2i = Vector2i.ZERO
## The goal tiles, tried in order when the request is served.
var goals: Array[Vector2i] = []


## A save dict; cells as [x, y] arrays.
func to_dict() -> Dictionary:
	var cells: Array = []
	for cell: Vector2i in goals:
		cells.append([cell.x, cell.y])
	return {
		"requester": requester,
		"map": map_id,
		"from": [from.x, from.y],
		"goals": cells,
	}


## Rebuilds a request from [method to_dict].
static func from_dict(d: Dictionary) -> PathRequest:
	var r: PathRequest = PathRequest.new()
	r.requester = DataRead.as_int(d.get("requester"))
	r.map_id = DataRead.as_string_name(d.get("map"))
	var start: Array = DataRead.as_array(d.get("from"))
	if start.size() == 2:
		r.from = Vector2i(DataRead.as_int(start[0]), DataRead.as_int(start[1]))
	for cell: Variant in DataRead.as_array(d.get("goals")):
		var xy: Array = DataRead.as_array(cell)
		if xy.size() == 2:
			r.goals.append(Vector2i(DataRead.as_int(xy[0]), DataRead.as_int(xy[1])))
	return r
