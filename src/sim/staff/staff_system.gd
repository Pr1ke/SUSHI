class_name StaffSystem
extends SimSystem
## Owns the [class JobBoard] and the [class PathPlanner] (M1-06, design M1-06 §3).
## For now the tick only feeds structure events into the planner's grids; there
## are no staff members yet. Later packets add:
## - P02c: staff members (hiring, roles, shifts), moving along the planner's paths,
##   reserving [class Job]s and working them with [class JobWork];
## - P02d: haul jobs (loading, belts, crates) and job posting from the farm systems;
## - P02e: the owner's job queue UI plumbing (rest of D9) and job events polish.
## It pushes no events yet.

## System id (and save key).
const ID: StringName = &"staff"

## The world's pending jobs.
var board: JobBoard = JobBoard.new()
## Per-map path grids and path requests (P02a).
var planner: PathPlanner = PathPlanner.new()


## The staff system, or null when none is registered.
static func of(world: SimWorld) -> StaffSystem:
	return world.system(ID) as StaffSystem


## See [method SimSystem.system_id].
func system_id() -> StringName:
	return ID


## See [method SimSystem.order].
func order() -> int:
	return TickOrder.JOBS


## Advances one tick: feeds structure events into the planner's grids (P02c adds
## staff movement and job work).
func tick(world: SimWorld, _dt_min: float) -> void:
	planner.apply_events(world)


## Coarse step (P02c adds staff work here too).
func fast_forward(world: SimWorld, _dt_min: float) -> void:
	planner.apply_events(world)


## See [method SimSystem.save_state].
func save_state() -> Dictionary:
	return {"board": board.to_dict(), "planner": planner.to_dict()}


## See [method SimSystem.load_state]. Must accept {} (old saves).
func load_state(data: Dictionary) -> void:
	var board_data: Dictionary = DataRead.as_dict(data.get("board", {}))
	if board_data.is_empty():
		board = JobBoard.new()
	else:
		board = JobBoard.from_dict(board_data)
	planner = PathPlanner.from_dict(DataRead.as_dict(data.get("planner", {})))
