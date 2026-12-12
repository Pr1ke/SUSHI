class_name StaffMovement
extends RefCounted
## How a staff member moves and works between map transfers (M1-06, design
## M1-06 §4): taking the planner's answer, walking a budget of tiles per tick,
## starting the work, finishing it and putting a carried crate down. Static
## helpers called by [class StaffSystem]; the transfer states live in
## [class StaffTransfer].


## Takes the planner's answer to the member's request: re-requests when the
## answer never came (a load lost the queue), keeps waiting while it is queued,
## and walks the cells it got. A request without a job (a trip home, M1-06) ends
## in [method StaffTransfer.arrive_end].
static func take_path(system: StaffSystem, world: SimWorld, m: StaffMember) -> void:
	var result: PathResult = system.planner.take_result(m.id)
	if result == null:
		if not system.planner.is_queued(m.id):
			system.request(world, m)
		return
	if not result.ok:
		system.unreachable(world, m)
		return
	m.path = result.cells
	m.path_index = mini(1, m.path.size())          # cells[0] is where the walk started
	m.state = StaffMember.WALKING
	if m.path.size() <= 1:
		if system.board.job(m.job_id) == null:
			StaffTransfer.arrive_end(system, world, m)
		else:
			arrive(system, world, m)


## Walks up to [param budget] tiles along the path. A path cell that stopped being
## walkable mid-way makes the member ask for a new path; [method JobWork.goals]
## then recomputes the goals, so a goal tile covered by a new building leads to
## a new one.
static func walk(system: StaffSystem, world: SimWorld, m: StaffMember, budget: float) -> void:
	var grid: PathGrid = system.planner.grid(world, m.map_id)
	if grid == null:
		m.state = StaffMember.IDLE
		return
	while budget > 0.0 and m.path_index < m.path.size():
		var next: Vector2i = m.path[m.path_index]
		if not grid.is_walkable(next):
			system.request(world, m)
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
		if system.board.job(m.job_id) == null:
			StaffTransfer.arrive_end(system, world, m)   # no job: a trip home (M1-06)
		else:
			arrive(system, world, m)


## The work has begun: the member faces the job and counts its work time down,
## faster with skill. A member mid-transfer (walking to a door, M1-06) instead
## goes into [constant StaffMember.TRANSFER] ([method StaffTransfer.arrive_home]).
static func arrive(system: StaffSystem, world: SimWorld, m: StaffMember) -> void:
	var work: Job = system.board.job(m.job_id)
	if work == null:
		m.state = StaffMember.IDLE
		return
	var tuning: StaffTuning = world.content.balance().staff
	if not m.transfer_to.is_empty():
		arrive_home(system, world, m, tuning)
		return
	m.state = StaffMember.WORKING
	m.work_left_min = JobWork.work_minutes(world, work, tuning) / (1.0 + tuning.skill_speed_step * maxi(m.skill - 1, 0))
	var structure: PlacedStructure = world.map(m.map_id).structure(work.target_id)
	if structure != null:
		var centre: Vector2 = Vector2(structure.rect().get_center())
		var direction: Vector2 = centre - m.pos_curr
		if direction.length_squared() > 0.0:
			m.facing = direction.normalized()


## The work time is up: the effect runs, the job leaves the board, the member is
## idle again — or off shift at once when its hours are over
## ([class StaffShifts], M1-06 §8). A haul pickup returns
## [constant JobWork.CONTINUE]: the member keeps the job (still reserved), turns
## to leg 1 and walks to the drop goals.
static func finish(system: StaffSystem, world: SimWorld, m: StaffMember) -> void:
	var work: Job = system.board.job(m.job_id)
	if work == null:
		drop_carry(system, world, m)
		m.state = StaffMember.IDLE
		m.job_id = 0
		return
	var reason: String = JobWork.finish(world, work, m)
	if reason == JobWork.CONTINUE:
		m.leg = 1
		m.path.clear()
		m.path_index = 0
		system.request(world, m)
		return
	if reason.is_empty():
		world.events.push(&"job_done", work.id)
	else:
		world.events.push(&"job_failed", work.id,
				{"staff": m.id, "kind": String(work.kind), "reason": reason})
	system.board.complete(work.id)
	m.job_id = 0
	m.leg = 0
	m.state = StaffMember.IDLE
	m.path.clear()
	m.path_index = 0
	if not StaffShifts.is_on_shift(m, world.clock.minute_of_day_whole()):
		StaffShifts.step_off_after_job(system, world, m)


## Puts whatever [param m] carries down as loose crates (nothing is lost) and
## forgets the haul leg.
static func drop_carry(_system: StaffSystem, world: SimWorld, m: StaffMember) -> void:
	if m.carry.is_empty():
		return
	Inventory.drop_loose(world, m.map_id, m.cell(), m.carry, m.id)
	m.carry = [] as Array[ItemStack]
	m.leg = 0


## The member stands at its goal with a transfer pending: the door countdown
## starts ([method StaffTransfer.arrive_home]).
static func arrive_home(system: StaffSystem, world: SimWorld, m: StaffMember, tuning: StaffTuning) -> void:
	StaffTransfer.arrive_home(system, world, m, m.transfer_to, tuning)
