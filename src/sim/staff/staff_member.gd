class_name StaffMember
extends RefCounted
## One staff agent (M1-06, design M1-06 §4): who they are, where they stand and
## what they are doing. Plain data owned by [class StaffSystem]; the view reads
## [member pos_prev] and [member pos_curr] to interpolate between ticks.

## The role of the free starter agent: does any job, draws no wage.
const OWNER: StringName = &"owner"
## The [class EntityStore] kind of a staff entity.
const ENTITY_KIND: StringName = &"staff"
## No job right now.
const IDLE: StringName = &"idle"
## Waiting for [class PathPlanner] to answer a request.
const WAITING_PATH: StringName = &"waiting_path"
## Walking along [member path] toward the job.
const WALKING: StringName = &"walking"
## Counting down [member work_left_min] at the job.
const WORKING: StringName = &"working"
## Between maps: the member walks through a door and is hidden for
## [member transfer_left_min] game minutes ([class StaffTransfer], M1-06).
const TRANSFER: StringName = &"transfer"
## Past its shift hours: the member walked to the staff entrance and is hidden
## from [method StaffSystem.members_on] until the shift starts again
## ([class StaffShifts], M1-06 §8).
const OFF_SHIFT: StringName = &"off_shift"

## Entity id (the id in [class EntityStore] and [class StaffSystem.members]).
var id: int = 0
## The role ([constant OWNER] or a hired role such as `porter`).
var role: StringName = &""
## Skill 1..5; higher works faster ([method JobWork.work_minutes]) and earns more.
var skill: int = 1
## Name shown in the UI.
var display_name: String = ""
## The map the agent is on (map transfer is P02e).
var map_id: StringName = &""
## The map the agent belongs to (set by [method StaffSystem.add_member]); the
## Owner comes home to it when there is nothing left to do away from it (M1-06).
var home_map: StringName = &""
## The map the agent is heading to when mid-transfer, `&""` otherwise
## ([class StaffTransfer], M1-06).
var transfer_to: StringName = &""
## Game minutes left of the map transfer (TRANSFER state only).
var transfer_left_min: float = 0.0
## Position at the start of the tick (the view interpolates with it).
var pos_prev: Vector2 = Vector2.ZERO
## Position now, in tiles; the agent stands at the centre of [method cell].
var pos_curr: Vector2 = Vector2.ZERO
## The direction of the last step, for facing.
var facing: Vector2 = Vector2.DOWN
## One of the state constants above.
var state: StringName = IDLE
## The [class Job] being done, 0 when none.
var job_id: int = 0
## Cells toward the job (cells[0] is where the walk started).
var path: Array[Vector2i] = []
## Index of the cell being walked to in [member path].
var path_index: int = 0
## Game minutes of work left (WORKING state).
var work_left_min: float = 0.0
## What the agent carries (hauling, P02d).
var carry: Array[ItemStack] = []
## A kitchen plate the agent carries (M1-11: a cook to the pass, a server to a
## customer); null when it carries no plate. A member carries either a crate
## ([member carry]) or a plate, never both.
var plate: Plate = null
## The leg of a haul job the agent is on: 0 = pick up, 1 = drop off.
var leg: int = 0
## True when the last job was unreachable; cleared when the next job starts.
var alert: bool = false
## First minute of the shift, minutes of the day (inclusive); [member StaffShifts].
var shift_start: int = 0
## Last minute of the shift, minutes of the day (exclusive).
var shift_end: int = 0
## Per-agent variation for cosmetic idle animation (view only).
var look_seed: int = 0


## True for the free starter agent.
func is_owner() -> bool:
	return role == OWNER


## True when [param minute_of_day] (0..1439) is inside
## [[member shift_start], [member shift_end]). The Owner is always on.
func is_on_shift(minute_of_day: int) -> bool:
	if is_owner():
		return true
	return minute_of_day >= shift_start and minute_of_day < shift_end


## The tile the agent stands on.
func cell() -> Vector2i:
	return Vector2i(floori(pos_curr.x), floori(pos_curr.y))


## Puts the agent at the centre of [param c] and forgets the path.
func place_at(c: Vector2i) -> void:
	pos_prev = Vector2(c) + Vector2(0.5, 0.5)
	pos_curr = pos_prev
	path.clear()
	path_index = 0


## Starts a tick: remembers where the agent stood at the end of the last one.
func begin_tick() -> void:
	pos_prev = pos_curr


## JSON-safe dict of the member (positions and [member work_left_min] through
## [class ExactFloat], [member carry] through [method ItemStack.to_save_dict],
## [member plate] through [method Plate.to_dict] or null).
func to_dict() -> Dictionary:
	var path_list: Array = []
	for step: Vector2i in path:
		path_list.append([step.x, step.y])
	var carry_list: Array = []
	for stack: ItemStack in carry:
		carry_list.append(stack.to_save_dict())
	var plate_data: Variant = null
	if plate != null:
		plate_data = plate.to_dict()
	return {
		"id": id,
		"role": String(role),
		"skill": skill,
		"display_name": display_name,
		"map_id": String(map_id),
		"home_map": String(home_map),
		"transfer_to": String(transfer_to),
		"transfer_left_min": ExactFloat.encode(transfer_left_min),
		"pos_prev": [ExactFloat.encode(pos_prev.x), ExactFloat.encode(pos_prev.y)],
		"pos_curr": [ExactFloat.encode(pos_curr.x), ExactFloat.encode(pos_curr.y)],
		"facing": [ExactFloat.encode(facing.x), ExactFloat.encode(facing.y)],
		"state": String(state),
		"job_id": job_id,
		"path": path_list,
		"path_index": path_index,
		"work_left_min": ExactFloat.encode(work_left_min),
		"carry": carry_list,
		"plate": plate_data,
		"leg": leg,
		"alert": alert,
		"look_seed": look_seed,
		"shift_start": shift_start,
		"shift_end": shift_end,
	}


## Rebuilds a member from [method to_dict].
static func from_dict(d: Dictionary) -> StaffMember:
	var m: StaffMember = StaffMember.new()
	m.id = DataRead.as_int(d.get("id", 0))
	m.role = DataRead.as_string_name(d.get("role", ""))
	m.skill = DataRead.as_int(d.get("skill", 1))
	m.display_name = DataRead.as_string(d.get("display_name", ""))
	m.map_id = DataRead.as_string_name(d.get("map_id", ""))
	m.home_map = DataRead.as_string_name(d.get("home_map", ""))
	m.transfer_to = DataRead.as_string_name(d.get("transfer_to", &""))
	m.transfer_left_min = ExactFloat.decode(d.get("transfer_left_min", 0.0))
	var prev: Array = DataRead.as_array(d.get("pos_prev", []))
	m.pos_prev = _vector(prev, 0.0)
	var curr: Array = DataRead.as_array(d.get("pos_curr", []))
	m.pos_curr = _vector(curr, 0.5)
	var look: Array = DataRead.as_array(d.get("facing", []))
	m.facing = _vector(look, -1.0)
	m.state = DataRead.as_string_name(d.get("state", IDLE))
	m.job_id = DataRead.as_int(d.get("job_id", 0))
	var path_list: Array = DataRead.as_array(d.get("path", []))
	for entry: Variant in path_list:
		var pair: Array = DataRead.as_array(entry)
		m.path.append(Vector2i(DataRead.as_int(pair[0], 0) if pair.size() > 0 else 0,
				DataRead.as_int(pair[1], 0) if pair.size() > 1 else 0))
	m.path_index = DataRead.as_int(d.get("path_index", 0))
	m.work_left_min = ExactFloat.decode(d.get("work_left_min", 0.0))
	var carry_list: Array = DataRead.as_array(d.get("carry", []))
	for entry: Variant in carry_list:
		m.carry.append(ItemStack.from_dict(DataRead.as_dict(entry)))
	if d.get("plate") != null:
		m.plate = Plate.from_dict(DataRead.as_dict(d.get("plate")))
	m.leg = DataRead.as_int(d.get("leg", 0))
	m.alert = DataRead.as_bool(d.get("alert", false))
	m.look_seed = DataRead.as_int(d.get("look_seed", 0))
	m.shift_start = DataRead.as_int(d.get("shift_start", 0))
	m.shift_end = DataRead.as_int(d.get("shift_end", 0))
	return m


## The [x, y] list [param value] as floats, [param fallback] for a short list.
static func _vector(value: Array, fallback: float) -> Vector2:
	return Vector2(ExactFloat.decode(value[0] if value.size() > 0 else null, fallback),
			ExactFloat.decode(value[1] if value.size() > 1 else null, fallback))
