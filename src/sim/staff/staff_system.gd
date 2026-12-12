class_name StaffSystem
extends SimSystem
## The staff of the world (M1-06, design M1-06 §4): the [StaffMember]s, their
## [JobBoard] of pending [Job]s, and their [PathPlanner] of per-map [PathGrid]s.
## Owns the entities of kind [constant StaffMember.ENTITY_KIND] and the wages
## [EconomySystem] collects through [method daily_wages].
##
## The Owner crosses between the farm and its restaurant (M1-06, design
## M1-06 §5): a clicked job on another map sends it through the door
## ([class StaffTransfer]), and with nothing to do away from home it heads back.
## Ordinary staff never change maps (GDD §11). Moving and working are done by
## [class StaffMovement]; the transfer states by [class StaffTransfer].
##
## One tick, in order:
## 1. structure events go into the planner's grids ([method PathPlanner.apply_events]);
## 2. the planner serves at most `staff.path_requests_per_tick` path requests;
## 3. every member, by id: remembers its previous position, then acts on its state
##    (TRANSFER counts down, WAITING_PATH takes the planner's answer, WALKING walks
##    a budget of `walk_tiles_per_min * dt_min` tiles, WORKING counts `work_left_min` down);
## 4. every `assign_interval_ticks` ticks, every IDLE member takes
##    [method JobBoard.best_for] and asks for a path to it; an Owner idle away
##    from home with nothing to do heads home instead.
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
## The indices of [member StaffTuning.hire_candidates] that were hired, in hire
## order (M1-06 §7); [method HireStaffCommand] refuses a second hire of one.
var _hired: Array[int] = []
## Jobs the members finished in fast-forward steps since the world was created
## (saved; tests compare it with live play, M1-06 §8).
var ff_jobs_done: int = 0
## Fast-forward steps in which a member went off shift (saved).
var ff_off_shift_steps: int = 0
## Fast-forward steps in which a member came back on shift (saved).
var ff_back_on_shift: int = 0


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
## [param cell] of [param map_id]. The entity is created in the world;
## [member StaffMember.home_map] is [param map_id].
func add_member(world: SimWorld, role: StringName, skill: int, display_name: String,
		map_id: StringName, cell: Vector2i) -> StaffMember:
	var m: StaffMember = StaffMember.new()
	m.id = world.entities.create(StaffMember.ENTITY_KIND)
	m.role = role
	m.skill = skill
	m.display_name = display_name
	m.map_id = map_id
	m.home_map = map_id
	m.place_at(cell)
	StaffShifts.assign_shift(world, m)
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


## The members on [param map_id], by ascending id. Members in
## [constant StaffMember.TRANSFER] are skipped: they are between maps.
func members_on(map_id: StringName) -> Array[StaffMember]:
	var out: Array[StaffMember] = []
	for m: StaffMember in members():
		if m.map_id == map_id and m.state != StaffMember.TRANSFER \
				and m.state != StaffMember.OFF_SHIFT:
			out.append(m)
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


## The indices of [member StaffTuning.hire_candidates] already hired, in hire
## order. [method HireStaffCommand] records one per hire; a copy, so callers can
## only append.
func hired_indices() -> Array[int]:
	return _hired.duplicate()


## True when the candidate [param index] was hired.
func is_hired(index: int) -> bool:
	return _hired.has(index)


## Remembers that candidate [param index] was hired.
func mark_hired(index: int) -> void:
	if not _hired.has(index):
		_hired.append(index)


## Everyone who is present on [param map_id]: the members of
## [method members_on] plus those in [constant StaffMember.OFF_SHIFT] (hidden at
## the staff entrance, M1-06 §8). By ascending id.
func everyone_on(map_id: StringName) -> Array[StaffMember]:
	var out: Array[StaffMember] = []
	for m: StaffMember in members():
		if m.map_id == map_id and m.state != StaffMember.TRANSFER:
			out.append(m)
	return out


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
	if auto_jobs and world.tick % tuning.scan_interval_ticks == 0:
		JobProducers.scan(world, board, tuning)
	planner.serve(world, tuning.path_requests_per_tick)
	var minute_of_day: int = world.clock.minute_of_day_whole()
	for m: StaffMember in members():
		m.begin_tick()
		if StaffShifts.step(self, world, m):
			continue
		if m.state == StaffMember.TRANSFER:
			StaffTransfer.step(self, world, m, tuning, dt_min)
		else:
			_act(world, m, tuning, dt_min)
	if tuning.assign_interval_ticks > 0 and world.tick % tuning.assign_interval_ticks == 0:
		for m: StaffMember in members():
			if m.state == StaffMember.IDLE and StaffShifts.is_on_shift(m, minute_of_day):
				if StaffTransfer.should_return_home(self, world, m):
					StaffTransfer.go_home(self, world, m)
				else:
					_assign(world, m)


## Coarse step of [param dt_min] minutes (30 by default): structure events, then
## the aggregate work of every member on shift ([class StaffFastForward], M1-06
## §8). Never more work than live play would do: the budget is only
## `LivestockTuning.ff_efficiency` of the step and there are no partial jobs.
func fast_forward(world: SimWorld, dt_min: float) -> void:
	var summary: StaffFastForward.Summary = StaffFastForward.run(world, self, dt_min)
	ff_jobs_done += summary.jobs_done
	ff_off_shift_steps += summary.went_off_shift
	ff_back_on_shift += summary.came_back


## See [method SimSystem.save_state].
func save_state() -> Dictionary:
	var list: Array = []
	for m: StaffMember in members():
		list.append(m.to_dict())
	return {"board": board.to_dict(), "planner": planner.to_dict(), "members": list, "auto_jobs": auto_jobs,
			"hired": _hired.duplicate(), "ff_jobs_done": ff_jobs_done,
			"ff_off_shift_steps": ff_off_shift_steps, "ff_back_on_shift": ff_back_on_shift}


## See [method SimSystem.load_state]. Must accept {} (old saves).
func load_state(data: Dictionary) -> void:
	var board_data: Dictionary = DataRead.as_dict(data.get("board", {}))
	if board_data.is_empty():
		board = JobBoard.new()
	else:
		board = JobBoard.from_dict(board_data)
	planner = PathPlanner.from_dict(DataRead.as_dict(data.get("planner", {})))
	auto_jobs = DataRead.as_bool(data.get("auto_jobs", true))
	_hired = []
	for entry: Variant in DataRead.as_array(data.get("hired", [])):
		_hired.append(DataRead.as_int(entry))
	ff_jobs_done = DataRead.as_int(data.get("ff_jobs_done", 0))
	ff_off_shift_steps = DataRead.as_int(data.get("ff_off_shift_steps", 0))
	ff_back_on_shift = DataRead.as_int(data.get("ff_back_on_shift", 0))
	_members.clear()
	for entry: Variant in DataRead.as_array(data.get("members", [])):
		var m: StaffMember = StaffMember.from_dict(DataRead.as_dict(entry))
		if m.id != 0:
			_members[m.id] = m


## One member's step in its current state; moving and working are delegated to
## [class StaffMovement].
func _act(world: SimWorld, m: StaffMember, tuning: StaffTuning, dt_min: float) -> void:
	match m.state:
		StaffMember.WAITING_PATH:
			StaffMovement.take_path(self, world, m)
		StaffMember.WALKING:
			StaffMovement.walk(self, world, m, tuning.walk_tiles_per_min * dt_min)
		StaffMember.WORKING:
			m.work_left_min -= dt_min
			if m.work_left_min <= 0.0:
				StaffMovement.finish(self, world, m)
		_:
			if m.job_id != 0 and board.job(m.job_id) == null:
				StaffMovement.drop_carry(self, world, m)   # the job vanished: the carry goes down
				m.job_id = 0
				m.path.clear()


## Gives [param m] the best job and asks for a path to it. A job on another map
## sends the Owner there through the door ([method StaffTransfer], M1-06); other
## members skip it.
func _assign(world: SimWorld, m: StaffMember) -> void:
	var goal: Job = board.best_for(m.id, m.role, m.is_owner(), m.map_id, m.cell())
	if goal == null:
		return
	if goal.map_id != m.map_id:
		if not m.is_owner():
			return                              # ordinary staff never change maps (GDD §11)
		var hop: StringName = MapDoors.next_hop(world, m.map_id, goal.map_id)
		if not board.reserve(goal.id, m.id):
			return
		m.job_id = goal.id
		begin_transfer(world, m, hop)
		return
	if not board.reserve(goal.id, m.id):
		return
	m.job_id = goal.id
	m.alert = false
	var goals: Array[Vector2i] = JobWork.goals(world, goal, planner.grid(world, m.map_id), m.cell())
	if goals.is_empty():
		unreachable(world, m)
		return
	planner.request(m.id, m.map_id, m.cell(), goals)
	m.state = StaffMember.WAITING_PATH
	world.events.push(&"job_started", goal.id, {"staff": m.id, "kind": String(goal.kind)})


## Asks the planner for a path from the member to [param cell] (no job: a trip to
## the staff entrance at the end of a shift, [class StaffShifts]).
func request_cell(_world: SimWorld, m: StaffMember, cell: Vector2i) -> void:
	planner.request(m.id, m.map_id, m.cell(), [cell])
	m.state = StaffMember.WAITING_PATH


## Asks the planner for a path from the member to its job's goals again (the
## goals of the leg the member is on, [member StaffMember.leg]). Called by
## [class StaffTransfer] and [class StaffMovement] when a request is needed.
func request(world: SimWorld, m: StaffMember) -> void:
	var work: Job = board.job(m.job_id)
	if work == null:
		m.state = StaffMember.IDLE
		return
	var goals: Array[Vector2i] = JobWork.goals(world, work, planner.grid(world, m.map_id), m.cell(), m.leg)
	if goals.is_empty():
		unreachable(world, m)
		return
	if goals.size() == 1 and goals[0] == m.cell():
		StaffMovement.arrive(self, world, m)     # already standing on the goal: no request needed
		return
	planner.request(m.id, m.map_id, m.cell(), goals)
	m.state = StaffMember.WAITING_PATH


## Sends the Owner toward `to_map` (one hop, [method MapDoors.next_hop]): walks
## to the exit tile ([method MapDoors.exit_tile]) and then transfers
## ([method StaffTransfer.arrive_home]). With no job it is a trip home; with a
## job the job stays reserved. When the exit tile is missing or unreachable the
## job is released ([method unreachable], nothing is lost) and the member goes
## idle.
func begin_transfer(world: SimWorld, m: StaffMember, to_map: StringName) -> void:
	m.transfer_to = to_map
	var exit: Vector2i = MapDoors.exit_tile(world, m.map_id, to_map)
	if exit == Vector2i(-1, -1):
		unreachable(world, m)
		return
	planner.request(m.id, m.map_id, m.cell(), [exit])
	m.state = StaffMember.WAITING_PATH


## Nobody can reach the job: it is cooled down on the board and the member is
## flagged until its next job. The carry goes down first, so nothing is lost.
func unreachable(world: SimWorld, m: StaffMember) -> void:
	var work: Job = board.job(m.job_id)
	if work != null:
		board.mark_unreachable(work.id, world.tick,
				GameClock.ticks_from_minutes(world.content.balance().staff.unreachable_retry_minutes))
		world.events.push(&"job_unreachable", work.id, {"staff": m.id, "kind": String(work.kind)})
	m.alert = true
	StaffMovement.drop_carry(self, world, m)     # the crate goes down before the job is released
	m.job_id = 0
	m.transfer_to = &""                          # a trip toward another map ends here (M1-06)
	m.state = StaffMember.IDLE
	m.path.clear()
	m.path_index = 0
	planner.cancel(m.id)
