class_name JobWork
extends RefCounted
## Maps a [class Job] to the instant command that does its effect (M1-06).
## The instant commands stay the source of truth for scenarios, tests and the
## Owner's click ([class QueueOwnerJobCommand] validates through [method check]).

## The instant command that does [param job]'s effect, or null for kinds without
## one (haul, and the M1-08/M1-11 kinds).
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
