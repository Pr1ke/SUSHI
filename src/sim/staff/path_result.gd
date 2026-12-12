class_name PathResult
extends RefCounted
## The answer to one [PathRequest] (M1-06), stored in [PathPlanner._results]
## until the requester takes it with [method PathPlanner.take_result].

## The requester's entity id.
var requester: int = 0
## True when a path was found.
var ok: bool = false
## The path from the snapped start to the goal (empty when [member ok] is false).
var cells: Array[Vector2i] = []


## The goal cell (the last [member cells]), or Vector2i(-1, -1) when there is none.
func goal() -> Vector2i:
	return cells[cells.size() - 1] if not cells.is_empty() else Vector2i(-1, -1)
