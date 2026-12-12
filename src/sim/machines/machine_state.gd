class_name MachineState
extends RefCounted
## One machine or kitchen station on a map (M1-08, design M1-08 §2): the
## [MachineDef] it is built from, its input and output [ItemBuffer]s, the recipe
## of the batch in progress, its time so far and its [member status]
## ([MachineSystem] pushes [code]&"machine_status"[/code] when it changes). The
## owner ([MachineSystem]) changes the buffers through its own methods; nothing
## else touches this state directly.

## Work: the machine is running a batch (an operator is working on it, or a
## machine without an operator has started a batch).
const WORKING: StringName = &"working"
## Nothing is wrong, but nothing moves either (an operator machine waits for its
## operate job to be picked up).
const IDLE: StringName = &"idle"
## No recipe of the group has all its inputs in the input buffer.
const NO_INPUT: StringName = &"no_input"
## A recipe has its inputs, but the output buffer is full.
const OUTPUT_FULL: StringName = &"output_full"
## The machine needs an operator and none is on the way.
const NO_STAFF: StringName = &"no_staff"
## Broken (unused until M2).
const BROKEN: StringName = &"broken"
## Every status.
const STATUSES: Array[StringName] = [WORKING, IDLE, NO_INPUT, OUTPUT_FULL, NO_STAFF, BROKEN]

## Structure id (also the buffers' owner id).
var id: int = 0
## Map it stands on.
var map_id: StringName = &""
## Its top-left tile.
var origin: Vector2i = Vector2i.ZERO
## The [MachineDef] id.
var def_id: StringName = &""
## Inputs of the next batch (role [constant ItemBuffer.INPUT]).
var input: ItemBuffer = ItemBuffer.create(ItemBuffer.INPUT, &"", Vector2i.ZERO)
## Products of finished batches (role [constant ItemBuffer.OUTPUT]).
var output: ItemBuffer = ItemBuffer.create(ItemBuffer.OUTPUT, &"", Vector2i.ZERO)
## The recipe of the batch in progress, [code]&""[/code] when none has started.
var recipe_id: StringName = &""
## Game minutes of the batch in progress so far (machines without an operator).
var progress_min: float = 0.0
## One of [constant STATUSES].
var status: StringName = IDLE
## Batches done since creation (saved, for tests and metrics).
var batches: int = 0
## Lowest grade of the stacks the batch under way consumed (design M1-11).
var batch_grade: int = BalanceDef.GRADES.size() - 1
## Lowest freshness of the batch under way's decaying inputs (100 when it has none).
var batch_freshness: float = 100.0


## A machine with empty input and output buffers of [param in_crates] and
## [param out_crates] crates.
static func create(p_id: int, p_map: StringName, p_origin: Vector2i, p_def_id: StringName,
		p_in_crates: int, p_out_crates: int) -> MachineState:
	var m: MachineState = MachineState.new()
	m.id = p_id
	m.map_id = p_map
	m.origin = p_origin
	m.def_id = p_def_id
	m.input = ItemBuffer.create(ItemBuffer.INPUT, p_map, p_origin, p_id, Freshness.AMBIENT, p_in_crates)
	m.output = ItemBuffer.create(ItemBuffer.OUTPUT, p_map, p_origin, p_id, Freshness.AMBIENT, p_out_crates)
	return m


## The saved form (progress through [ExactFloat.encode], stacks safe).
func to_dict() -> Dictionary:
	return {"id": id, "map": String(map_id), "origin": [origin.x, origin.y], "def": String(def_id),
			"input": input.to_dict(), "output": output.to_dict(), "recipe": String(recipe_id),
			"progress": ExactFloat.encode(progress_min), "status": String(status), "batches": batches,
			"batch_grade": batch_grade, "batch_freshness": ExactFloat.encode(batch_freshness)}


## Rebuilds a state from [method to_dict].
static func from_dict(data: Dictionary) -> MachineState:
	var c: Array = DataRead.as_array(data.get("origin"))
	var p_origin: Vector2i = Vector2i(DataRead.as_int(c[0]), DataRead.as_int(c[1])) if c.size() == 2 else Vector2i.ZERO
	var m: MachineState = MachineState.new()
	m.id = DataRead.as_int(data.get("id"))
	m.map_id = DataRead.as_string_name(data.get("map"))
	m.origin = p_origin
	m.def_id = DataRead.as_string_name(data.get("def"))
	m.input = ItemBuffer.from_dict(DataRead.as_dict(data.get("input")))
	m.output = ItemBuffer.from_dict(DataRead.as_dict(data.get("output")))
	m.recipe_id = DataRead.as_string_name(data.get("recipe"))
	m.progress_min = ExactFloat.decode(data.get("progress"))
	m.status = DataRead.as_string_name(data.get("status"), IDLE)
	m.batches = DataRead.as_int(data.get("batches"))
	m.batch_grade = clampi(DataRead.as_int(data.get("batch_grade"), BalanceDef.GRADES.size() - 1), 0, BalanceDef.GRADES.size() - 1)
	m.batch_freshness = ExactFloat.decode(data.get("batch_freshness"), 100.0)
	return m
