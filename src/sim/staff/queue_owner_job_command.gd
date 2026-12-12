class_name QueueOwnerJobCommand
extends SimCommand
## The player's click: "Owner, do this" (M1-06, design D9). The UI (M1-13) issues
## it instead of the instant commands; those stay for scenarios, tests and
## [class JobWork]. On apply it posts an owner-only [class Job] on the
## [class JobBoard] and pushes `job_queued` (entity = job id, data
## `{"kind": String, "map": String}`).

## The map the work is on.
var map_id: StringName = &""
## The kind of job (one of [member Job.CLICKABLE]).
var kind: StringName = &""
## The tank id for tank kinds, 0 for plot kinds.
var target_id: int = 0
## The plot tile clicked, or the target's origin.
var cell: Vector2i = Vector2i.ZERO
## The crop to plant (plant jobs only).
var crop: StringName = &""


## A queued click. Every argument defaults, so the UI can build it incrementally.
func _init(p_map: StringName = &"", p_kind: StringName = &"", p_target: int = 0,
		p_cell: Vector2i = Vector2i.ZERO, p_crop: StringName = &"") -> void:
	map_id = p_map
	kind = p_kind
	target_id = p_target
	cell = p_cell
	crop = p_crop


## See [method SimCommand.type_id].
func type_id() -> StringName:
	return &"queue_owner_job"


## The job this click queues (owner_only; a plant job carries its crop).
func job_for(world: SimWorld) -> Job:
	var tuning: StaffTuning = world.content.balance().staff
	var payload: Dictionary = {"crop": String(crop)} if kind == Job.PLANT else {}
	return Job.make(kind, map_id, target_id, cell, tuning, true, payload)


## See [method SimCommand.validate].
func validate(world: SimWorld) -> String:
	if not Job.CLICKABLE.has(kind):
		return "Unknown job %s" % String(kind)
	if StaffSystem.of(world) == null:
		return "The staff system is not running"
	return JobWork.check(world, job_for(world))


## See [method SimCommand.apply].
func apply(world: SimWorld) -> void:
	var job: Job = job_for(world)
	var id: int = StaffSystem.of(world).board.post(job, world.tick)
	world.events.push(&"job_queued", id, {"kind": String(kind), "map": String(map_id)})


## See [method SimCommand.args_to_dict].
func args_to_dict() -> Dictionary:
	return {"map": String(map_id), "kind": String(kind), "target_id": target_id,
			"cell": [cell.x, cell.y], "crop": String(crop)}


## See [method SimCommand.args_from_dict].
func args_from_dict(args: Dictionary) -> void:
	map_id = DataRead.as_string_name(args.get("map"))
	kind = DataRead.as_string_name(args.get("kind"))
	target_id = DataRead.as_int(args.get("target_id", 0))
	var cell_array: Array = DataRead.as_array(args.get("cell", []))
	cell = Vector2i(DataRead.as_int(cell_array[0], 0) if cell_array.size() > 0 else 0,
			DataRead.as_int(cell_array[1], 0) if cell_array.size() > 1 else 0)
	crop = DataRead.as_string_name(args.get("crop"))
