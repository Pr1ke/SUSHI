class_name Job
extends RefCounted
## One piece of work for staff (M1-06, design M1-06 §3). Plain data on the
## [class JobBoard]: what to do, where, who may do it and who has reserved it.
## Jobs carry JSON-safe values only so the board saves with plain dicts.

## Feed a fish tank (instant command: [class FeedTankCommand]).
const FEED: StringName = &"feed"
## Harvest a full fish tank (instant command: [class HarvestTankCommand]).
const HARVEST_TANK: StringName = &"harvest_tank"
## Plant a crop in a plot (instant command: [class PlantCropCommand]).
const PLANT: StringName = &"plant"
## Harvest a ready plot (instant command: [class HarvestPlotCommand]).
const HARVEST_PLOT: StringName = &"harvest_plot"
## Water a plot (instant command: [class WaterPlotCommand]).
const WATER: StringName = &"water"
## Flood a paddy (instant command: [class FloodPaddyCommand]).
const FLOOD: StringName = &"flood"
## Haul items somewhere (P02d).
const HAUL: StringName = &"haul"
## Operate a processor building (M1-08).
const OPERATE: StringName = &"operate"
## Cook at a kitchen station (M1-08).
const COOK: StringName = &"cook"
## Serve a restaurant dish (M1-11).
const SERVE: StringName = &"serve"
## Clear a surface (M1-11).
const CLEAR: StringName = &"clear"
## Wash dishes (M1-11).
const WASH: StringName = &"wash"

## The role each kind needs. The Owner counts as every role.
const ROLE_FOR: Dictionary[StringName, StringName] = {
		&"feed": &"fish_handler", &"harvest_tank": &"fish_handler",
		&"plant": &"farmer", &"harvest_plot": &"farmer", &"water": &"farmer", &"flood": &"farmer",
		&"haul": &"porter", &"operate": &"processor", &"cook": &"cook",
		&"serve": &"server", &"clear": &"server", &"wash": &"dishwasher"}

## The kinds the player can click in M1 (each maps to an instant command;
## see [class JobWork]).
const CLICKABLE: Array[StringName] = [&"feed", &"harvest_tank", &"plant", &"harvest_plot", &"water", &"flood"]

## Unique on its board (assigned by [method JobBoard.post]); 0 before posting.
var id: int = 0
## What to do (one of the kind constants above).
var kind: StringName = &""
## The map the work happens on.
var map_id: StringName = &""
## The tank id for tank kinds, 0 for plot kinds.
var target_id: int = 0
## The plot tile clicked, or the target's origin.
var cell: Vector2i = Vector2i.ZERO
## The role needed ([constant ROLE_FOR]); empty when unknown.
var role: StringName = &""
## From [member StaffTuning.job_priority]; higher wins.
var priority: int = 0
## True for the Owner's clicked jobs (D9); staff never take them.
var owner_only: bool = false
## The staff id holding the job; 0 = free.
var reserved_by: int = 0
## The tick [method JobBoard.post] stored the job.
var created_tick: int = 0
## Kind-specific data with JSON-safe values only (a plant job has
## `{"crop": "rice"}`; a haul job comes in P02d).
var payload: Dictionary = {}


## Builds a job of [param kind] on [param map_id]: role from [constant ROLE_FOR],
## priority from [param tuning] (`job_priority[&"clicked"]` when [param owner_only],
## else `job_priority[kind]`).
static func make(p_kind: StringName, p_map_id: StringName, p_target_id: int, p_cell: Vector2i,
		tuning: StaffTuning, p_owner_only: bool = false, p_payload: Dictionary = {}) -> Job:
	var job: Job = Job.new()
	job.kind = p_kind
	job.map_id = p_map_id
	job.target_id = p_target_id
	job.cell = p_cell
	job.role = ROLE_FOR.get(p_kind, &"")
	job.owner_only = p_owner_only
	job.priority = tuning.job_priority[&"clicked"] if p_owner_only else tuning.job_priority.get(p_kind, 0)
	job.payload = p_payload
	return job


## The dedupe key: kind, map, target, cell and payload item ("" when absent).
func key() -> String:
	return "%s|%s|%d|%d,%d|%s" % [kind, map_id, target_id, cell.x, cell.y, payload.get("item", "")]


## JSON-safe dict of the job.
func to_dict() -> Dictionary:
	return {
		"id": id,
		"kind": String(kind),
		"map_id": String(map_id),
		"target_id": target_id,
		"cell": [cell.x, cell.y],
		"role": String(role),
		"priority": priority,
		"owner_only": owner_only,
		"reserved_by": reserved_by,
		"created_tick": created_tick,
		"payload": payload.duplicate(true),
	}


## Rebuilds a job from [method to_dict].
static func from_dict(d: Dictionary) -> Job:
	var job: Job = Job.new()
	job.id = DataRead.as_int(d.get("id", 0))
	job.kind = DataRead.as_string_name(d.get("kind", ""))
	job.map_id = DataRead.as_string_name(d.get("map_id", ""))
	job.target_id = DataRead.as_int(d.get("target_id", 0))
	var cell_array: Array = DataRead.as_array(d.get("cell", []))
	job.cell = Vector2i(DataRead.as_int(cell_array[0], 0) if cell_array.size() > 0 else 0,
			DataRead.as_int(cell_array[1], 0) if cell_array.size() > 1 else 0)
	job.role = DataRead.as_string_name(d.get("role", ""))
	job.priority = DataRead.as_int(d.get("priority", 0))
	job.owner_only = DataRead.as_bool(d.get("owner_only", false))
	job.reserved_by = DataRead.as_int(d.get("reserved_by", 0))
	job.created_tick = DataRead.as_int(d.get("created_tick", 0))
	job.payload = DataRead.as_dict(d.get("payload", {}))
	return job
