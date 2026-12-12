class_name JobWork
extends RefCounted
## Maps a [class Job] to the instant command that does its effect (M1-06).
## The instant commands stay the source of truth for scenarios, tests and the
## Owner's click ([class QueueOwnerJobCommand] validates through [method check]).

## The instant command that does [param job]'s effect, or null for kinds without
## one (haul until P02d, and the M1-08/M1-11 kinds).
static func command_for(job: Job) -> SimCommand:
	match job.kind:
		Job.FEED:
			return FeedTankCommand.new(job.map_id, job.target_id)
		Job.HARVEST_TANK:
			return HarvestTankCommand.new(job.map_id, job.target_id, 0.0)
		Job.PLANT:
			return PlantCropCommand.new(job.map_id, job.cell, DataRead.as_string_name(job.payload.get("crop")))
		Job.HARVEST_PLOT:
			return HarvestPlotCommand.new(job.map_id, job.cell)
		Job.WATER:
			return WaterPlotCommand.new(job.map_id, job.cell)
		Job.FLOOD:
			return FloodPaddyCommand.new(job.map_id, job.cell)
	return null


## Why the job can't be done now ("" when it can): the instant command's
## validate(), or "Nothing to do for <kind>" when [method command_for] is null
## and the kind is not haul.
static func check(world: SimWorld, job: Job) -> String:
	if job.kind == Job.HAUL:
		return ""
	var command: SimCommand = command_for(job)
	if command == null:
		return "Nothing to do for %s" % String(job.kind)
	return command.validate(world)


## Where to stand for [param job]: around its target structure (the walkable
## tiles next to its rect, [method PathGrid.work_tiles]) when [member Job.target_id]
## names a structure on [member Job.map_id]; else the job cell itself when it is
## walkable; else the walkable tiles around the job cell. Empty when there is
## nowhere to stand.
static func goals(world: SimWorld, job: Job, grid: PathGrid, from: Vector2i) -> Array[Vector2i]:
	if grid == null:
		return [] as Array[Vector2i]
	if job.target_id != 0:
		var structure: PlacedStructure = world.map(job.map_id).structure(job.target_id)
		if structure != null:
			var around: Array[Vector2i] = grid.work_tiles(structure.rect(), from)
			if not around.is_empty():
				return around
	if grid.is_walkable(job.cell):
		return [job.cell]
	var around_cell: Array[Vector2i] = grid.work_tiles(Rect2i(job.cell, Vector2i.ONE), from)
	if not around_cell.is_empty():
		return around_cell
	return [] as Array[Vector2i]


## The base work time of [param job] in game minutes:
## [member StaffTuning.work_minutes] for its kind, 1.0 when the kind has none
## (P02d refines plant and harvest_plot per tile, haul per pickup and drop).
static func work_minutes(_world: SimWorld, job: Job, tuning: StaffTuning) -> float:
	return tuning.work_minutes.get(job.kind, 1.0)


## Does [param job]'s effect now. Returns "" on success, or the reason it failed:
## the instant command's validate() and then apply(), or "Hauling comes in P02d"
## for a haul job.
static func finish(world: SimWorld, job: Job, _m: StaffMember) -> String:
	if job.kind == Job.HAUL:
		return "Hauling comes in P02d"
	var command: SimCommand = command_for(job)
	if command == null:
		return "Nothing to do for %s" % String(job.kind)
	var reason: String = command.validate(world)
	if not reason.is_empty():
		return reason
	command.apply(world)
	return ""
