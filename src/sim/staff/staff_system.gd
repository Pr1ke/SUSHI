class_name StaffSystem
extends SimSystem
## The staff of the world (M1-06, design M1-06 §4): the [StaffMember]s, their
## [JobBoard] of pending [Job]s, and their [PathPlanner] of per-map [PathGrid]s.
## Owns the entities of kind [constant StaffMember.ENTITY_KIND] and the wages
## [EconomySystem] collects through [method daily_wages].
##
## One tick, in order:
## 1. structure events go into the planner's grids ([method PathPlanner.apply_events]);
## 2. the planner serves at most `staff.path_requests_per_tick` path requests;
## 3. every member, by id: remembers its previous position, then acts on its state
##    (WAITING_PATH takes the planner's answer, WALKING walks a budget of
##    `walk_tiles_per_min * dt_min` tiles, WORKING counts `work_left_min` down);
## 4. every `assign_interval_ticks` ticks, every IDLE member takes
##    [method JobBoard.best_for] and asks for a path to it.
##
## Pushed events: `job_started` (entity = job id, data `{"staff", "kind"}`),
## `job_done` (entity = job id), `job_failed` (entity = job id, data
## `{"staff", "kind", "reason"}`) and `job_unreachable` (entity = job id, data
## `{"staff", "kind"}`).

## System id (and save key).
const ID: StringName = &"staff"

## The world's pending jobs.
var board: JobBoard = JobBoard.new()
## Per-map path grids and path requests (P02a).
var planner: PathPlanner = PathPlanner.new()
## The staff members, by ascending id.
var _members: Dictionary[int, StaffMember] = {}
## When true (the default), [class JobProducers] posts feed, auto-harvest,
## water, flood and haul jobs on its own every [member StaffTuning.scan_interval_ticks]
## ticks. Tests of other systems that a busy Owner would disturb set it to false.
var auto_jobs: bool = true


## The staff system, or null when none is registered.
static func of(world: SimWorld) -> StaffSystem:
	return world.system(ID) as StaffSystem


## See [method SimSystem.system_id].
func system_id() -> StringName:
	return ID


## See [method SimSystem.order].
func order() -> int:
	return TickOrder.JOBS


## Adds [param role] with [param skill] and [param display_name], standing on
## [param cell] of [param map_id]. The entity is created in the world.
func add_member(world: SimWorld, role: StringName, skill: int, display_name: String,
		map_id: StringName, cell: Vector2i) -> StaffMember:
	var m: StaffMember = StaffMember.new()
	m.id = world.entities.create(StaffMember.ENTITY_KIND)
	m.role = role
	m.skill = skill
	m.display_name = display_name
	m.map_id = map_id
	m.place_at(cell)
	_members[m.id] = m
	return m


## Creates the Owner at the staff entrance of the first outdoor map (sorted map
## ids), or of the first map; does nothing when an Owner already exists. Called
## by [NewGame.create_world].
func add_owner(world: SimWorld) -> StaffMember:
	if owner() != null:
		return owner()
	var map_id: StringName = &""
	for id: StringName in world.map_ids():
		var def: MapDef = world.content.map_def(id)
		if def != null and def.kind == WorldGrid.KIND_OUTDOOR:
			map_id = id
			break
		if map_id.is_empty():
			map_id = id
	if map_id.is_empty():
		return null
	return add_member(world, StaffMember.OWNER, 5, "Owner", map_id, entrance(world, map_id))


## The Owner, or null when the world has none.
func owner() -> StaffMember:
	for m: StaffMember in members():
		if m.is_owner():
			return m
	return null


## The member [param id], or null.
func member(id: int) -> StaffMember:
	return _members.get(id, null)


## Every member, by ascending id.
func members() -> Array[StaffMember]:
	var out: Array[StaffMember] = []
	for id: int in _members.keys():
		out.append(_members[id])
	out.sort_custom(func(a: StaffMember, b: StaffMember) -> bool: return a.id < b.id)
	return out


## The staff entrance of [param map_id]: the map's [member MapDef.staff_entrance]
## when it has a definition, otherwise the first walkable tile in row-major order
## (hand-built test maps). Vector2i(-1, -1) when the map has none.
func entrance(world: SimWorld, map_id: StringName) -> Vector2i:
	var def: MapDef = world.content.map_def(map_id)
	if def != null:
		return def.staff_entrance
	var grid: PathGrid = planner.grid(world, map_id)
	if grid == null:
		return Vector2i(-1, -1)
	for y: int in grid.size.y:
		for x: int in grid.size.x:
			var cell: Vector2i = Vector2i(x, y)
			if grid.is_walkable(cell):
				return cell
	return Vector2i(-1, -1)


## Wages per game day: the sum of [method BalanceDef.wage_for] over every member
## (the Owner draws 0). Read by [EconomySystem.total_daily_wages].
func daily_wages(world: SimWorld) -> int:
	var balance: BalanceDef = world.content.balance()
	var total: int = 0
	for m: StaffMember in members():
		total += balance.wage_for(m.role, m.skill)
	return total


## Advances one tick (see the class notes).
func tick(world: SimWorld, dt_min: float) -> void:
	planner.apply_events(world)
	var tuning: StaffTuning = world.content.balance().staff
	planner.serve(world, tuning.path_requests_per_tick)
	if auto_jobs and world.tick % tuning.scan_interval_ticks == 0:
		JobProducers.scan(world, board, tuning)
	for m: StaffMember in members():
		m.begin_tick()
		_act(world, m, tuning, dt_min)
	if tuning.assign_interval_ticks > 0 and world.tick % tuning.assign_interval_ticks == 0:
		for m: StaffMember in members():
			if m.state == StaffMember.IDLE:
				_assign(world, m)


## Coarse step: structure events only. Agents stay where they stand; the
## aggregate work of a fast-forward step comes with map transfer (P02e).
func fast_forward(world: SimWorld, _dt_min: float) -> void:
	planner.apply_events(world)


## See [method SimSystem.save_state].
func save_state() -> Dictionary:
	var list: Array = []
	for m: StaffMember in members():
		list.append(m.to_dict())
	return {"board": board.to_dict(), "planner": planner.to_dict(), "members": list, "auto_jobs": auto_jobs}


## See [method SimSystem.load_state]. Must accept {} (old saves).
func load_state(data: Dictionary) -> void:
	var board_data: Dictionary = DataRead.as_dict(data.get("board", {}))
	if board_data.is_empty():
		board = JobBoard.new()
	else:
		board = JobBoard.from_dict(board_data)
	planner = PathPlanner.from_dict(DataRead.as_dict(data.get("planner", {})))
	auto_jobs = DataRead.as_bool(data.get("auto_jobs", true))
	_members.clear()
	for entry: Variant in DataRead.as_array(data.get("members", [])):
		var m: StaffMember = StaffMember.from_dict(DataRead.as_dict(entry))
		if m.id != 0:
			_members[m.id] = m


## One member's step in its current state.
func _act(world: SimWorld, m: StaffMember, tuning: StaffTuning, dt_min: float) -> void:
	match m.state:
		StaffMember.WAITING_PATH:
			_take_path(world, m)
		StaffMember.WALKING:
			_walk(world, m, tuning.walk_tiles_per_min * dt_min)
		StaffMember.WORKING:
			m.work_left_min -= dt_min
			if m.work_left_min <= 0.0:
				_finish(world, m)
		_:
			if m.job_id != 0 and board.job(m.job_id) == null:
				_drop_carry(world, m)       # the job vanished: the carry goes down, nothing is lost
				m.job_id = 0
				m.path.clear()


## Takes the planner's answer to the member's request: re-requests when the
## answer never came (a load lost the queue), keeps waiting while it is queued,
## and walks the cells it got.
func _take_path(world: SimWorld, m: StaffMember) -> void:
	var result: PathResult = planner.take_result(m.id)
	if result == null:
		if not planner.is_queued(m.id):
			_request(world, m)
		return
	if not result.ok:
		_unreachable(world, m)
		return
	m.path = result.cells
	m.path_index = mini(1, m.path.size())          # cells[0] is where the walk started
	m.state = StaffMember.WALKING
	if m.path.size() <= 1:
		_arrive(world, m)


## Gives [param m] the best job and asks for a path to it. Nothing happens when
## there is no job, or when it is on another map (map transfer is P02e).
func _assign(world: SimWorld, m: StaffMember) -> void:
	var goal: Job = board.best_for(m.id, m.role, m.is_owner(), m.map_id, m.cell())
	if goal == null:
		return
	if goal.map_id != m.map_id:
		# Jobs on another map wait for map transfer (P02e); this member skips them.
		return                                       # not reserved, not flagged
	if not board.reserve(goal.id, m.id):
		return
	m.job_id = goal.id
	m.alert = false
	var goals: Array[Vector2i] = JobWork.goals(world, goal, planner.grid(world, m.map_id), m.cell())
	if goals.is_empty():
		_unreachable(world, m)
		return
	planner.request(m.id, m.map_id, m.cell(), goals)
	m.state = StaffMember.WAITING_PATH
	world.events.push(&"job_started", goal.id, {"staff": m.id, "kind": String(goal.kind)})


## Asks the planner for a path from the member to its job's goals again (the
## goals of the leg the member is on, [member StaffMember.leg]).
func _request(world: SimWorld, m: StaffMember) -> void:
	var work: Job = board.job(m.job_id)
	if work == null:
		m.state = StaffMember.IDLE
		return
	var goals: Array[Vector2i] = JobWork.goals(world, work, planner.grid(world, m.map_id), m.cell(), m.leg)
	if goals.is_empty():
		_unreachable(world, m)
		return
	planner.request(m.id, m.map_id, m.cell(), goals)
	m.state = StaffMember.WAITING_PATH


## Walks up to [param budget] tiles along the path. A path cell that stopped being
## walkable mid-way makes the member ask for a new path; [method JobWork.goals]
## then recomputes the goals, so a goal tile covered by a new building leads to
## a new one.
func _walk(world: SimWorld, m: StaffMember, budget: float) -> void:
	var grid: PathGrid = planner.grid(world, m.map_id)
	if grid == null:
		m.state = StaffMember.IDLE
		return
	while budget > 0.0 and m.path_index < m.path.size():
		var next: Vector2i = m.path[m.path_index]
		if not grid.is_walkable(next):
			_request(world, m)
			return
		var centre: Vector2 = Vector2(next) + Vector2(0.5, 0.5)
		var step: Vector2 = centre - m.pos_curr
		var distance: float = step.length()
		if distance <= budget:
			m.pos_curr = centre
			budget -= distance
			m.path_index += 1
			if step.length_squared() > 0.0:
				m.facing = step.normalized()
			continue
		m.pos_curr += step / distance * budget
		m.facing = step.normalized()
		budget = 0.0
	if m.path_index >= m.path.size():
		_arrive(world, m)


## The work has begun: the member faces the job and counts its work time down,
## faster with skill.
func _arrive(world: SimWorld, m: StaffMember) -> void:
	var work: Job = board.job(m.job_id)
	if work == null:
		m.state = StaffMember.IDLE
		return
	var t: StaffTuning = world.content.balance().staff
	m.state = StaffMember.WORKING
	m.work_left_min = JobWork.work_minutes(world, work, t) / (1.0 + t.skill_speed_step * maxi(m.skill - 1, 0))
	var structure: PlacedStructure = world.map(m.map_id).structure(work.target_id)
	if structure != null:
		var centre: Vector2 = Vector2(structure.rect().get_center())
		var direction: Vector2 = centre - m.pos_curr
		if direction.length_squared() > 0.0:
			m.facing = direction.normalized()


## The work time is up: the effect runs, the job leaves the board, the member is
## idle again. A haul pickup returns [constant JobWork.CONTINUE]: the member
## keeps the job (still reserved), turns to leg 1 and walks to the drop goals.
func _finish(world: SimWorld, m: StaffMember) -> void:
	var work: Job = board.job(m.job_id)
	if work == null:
		_drop_carry(world, m)
		m.state = StaffMember.IDLE
		m.job_id = 0
		return
	var reason: String = JobWork.finish(world, work, m)
	if reason == JobWork.CONTINUE:
		m.leg = 1
		m.path.clear()
		m.path_index = 0
		_request(world, m)
		return
	if reason.is_empty():
		world.events.push(&"job_done", work.id)
	else:
		world.events.push(&"job_failed", work.id,
				{"staff": m.id, "kind": String(work.kind), "reason": reason})
	board.complete(work.id)
	m.job_id = 0
	m.leg = 0
	m.state = StaffMember.IDLE
	m.path.clear()
	m.path_index = 0


## Puts whatever [param m] carries down as loose crates (nothing is lost) and
## forgets the haul leg.
func _drop_carry(world: SimWorld, m: StaffMember) -> void:
	if m.carry.is_empty():
		return
	Inventory.drop_loose(world, m.map_id, m.cell(), m.carry, m.id)
	m.carry = [] as Array[ItemStack]
	m.leg = 0


## Nobody can reach the job: it is cooled down on the board and the member is
## flagged until its next job.
func _unreachable(world: SimWorld, m: StaffMember) -> void:
	var work: Job = board.job(m.job_id)
	if work != null:
		board.mark_unreachable(work.id, world.tick,
				GameClock.ticks_from_minutes(world.content.balance().staff.unreachable_retry_minutes))
		world.events.push(&"job_unreachable", work.id, {"staff": m.id, "kind": String(work.kind)})
	m.alert = true
	_drop_carry(world, m)          # the crate goes down before the job is released: nothing is lost
	m.job_id = 0
	m.state = StaffMember.IDLE
	m.path.clear()
	m.path_index = 0
	planner.cancel(m.id)
