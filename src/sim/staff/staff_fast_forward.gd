class_name StaffFastForward
extends RefCounted
## The aggregate work of one coarse fast-forward step (M1-06 §8): every member
## that is on shift at the step's start minute and on its home map drops its
## current job and takes jobs until its budget of
## `dt_min * LivestockTuning.ff_efficiency` game minutes runs out,
## `StaffTuning.ff_jobs_per_step` jobs are done, or the board has nothing left.
## Off-shift members go to [constant StaffMember.OFF_SHIFT] and come back when
## their shift starts; members in [constant StaffMember.TRANSFER] finish straight
## away. Conservative by design: no partial jobs, and the budget is only
## `ff_efficiency` of the step, so a fast-forward never does more than live play.
## Static helpers called by [class StaffSystem.fast_forward].

## The work of one fast-forward step, counted across steps (saved).
class Summary:
	## Jobs the step's members finished.
	var jobs_done: int = 0
	## Members that went off shift during the step.
	var went_off_shift: int = 0
	## Members that came back at the start of their shift.
	var came_back: int = 0


## The one fast-forward step of [param world] (called by
## [method StaffSystem.fast_forward]).
static func run(world: SimWorld, system: StaffSystem, dt_min: float) -> Summary:
	var summary: Summary = Summary.new()
	system.planner.apply_events(world)
	var tuning: StaffTuning = world.content.balance().staff
	if system.auto_jobs:
		JobProducers.scan(world, system.board, tuning)
	var minute_of_day: int = world.clock.minute_of_day_whole()
	for m: StaffMember in system.members():
		m.begin_tick()
		if m.state == StaffMember.TRANSFER:
			finish_transfer(system, world, m)
			continue
		if not StaffShifts.is_on_shift(m, minute_of_day):
			if m.state == StaffMember.OFF_SHIFT:
				continue
			go_off_shift(system, world, m)
			summary.went_off_shift += 1
			continue
		if m.state == StaffMember.OFF_SHIFT:
			StaffShifts.step_on(system, world, m)
			summary.came_back += 1
			continue
		if m.map_id != m.home_map and not m.is_owner():
			continue        # ordinary staff never change maps (GDD §11)
		drop_current_job(system, world, m)
		work_loop(world, system, m, tuning, dt_min, summary)
	return summary


## One member takes jobs until its budget runs out ([class Summary.jobs_done]
## counts every job it finished).
static func work_loop(world: SimWorld, system: StaffSystem, m: StaffMember, tuning: StaffTuning,
		dt_min: float, summary: Summary) -> void:
	var budget: float = job_budget(world, dt_min)
	var done: int = 0
	while done < tuning.ff_jobs_per_step:
		var job: Job = next_job(world, system, m, tuning, dt_min)
		if job == null:
			break
		var cost: float = job_cost(world, system, m, tuning, job)
		if cost > budget:
			break
		if not system.board.reserve(job.id, m.id):
			break
		m.job_id = job.id
		world.events.push(&"job_started", job.id, {"staff": m.id, "kind": String(job.kind)})
		if do_job(world, system, m, job, tuning):
			system.board.complete(job.id)
			world.events.push(&"job_done", job.id)
			summary.jobs_done += 1
			done += 1
		budget -= cost
	m.state = StaffMember.IDLE


## The next job for [param m] on its own map that fits the step's budget: the
## highest priority first, then the cheapest. Null when there is none.
static func next_job(world: SimWorld, system: StaffSystem, m: StaffMember, tuning: StaffTuning,
		dt_min: float) -> Job:
	var budget: float = job_budget(world, dt_min)
	var best: Job = null
	var best_cost: float = 0.0
	var best_priority: int = 0
	for job: Job in system.board.jobs():
		if job.map_id != m.map_id or job.reserved_by != 0 or job.owner_only:
			continue
		if not (m.is_owner() or job.role == m.role or job.role == &""):
			continue
		var cost: float = job_cost(world, system, m, tuning, job)
		if cost > budget:
			continue
		if best == null or job.priority > best_priority \
				or (job.priority == best_priority and cost < best_cost):
			best = job
			best_cost = cost
			best_priority = job.priority
	return best


## The game minutes one fast-forward step gives a member:
## `dt_min * LivestockTuning.ff_efficiency`.
static func job_budget(world: SimWorld, dt_min: float) -> float:
	return dt_min * world.content.balance().livestock.ff_efficiency


## The game minutes [param job] costs [param m]: walking there, the work, and
## (for a haul) the walk to the drop-off and the second leg's work.
static func job_cost(world: SimWorld, system: StaffSystem, m: StaffMember, tuning: StaffTuning,
		job: Job) -> float:
	var grid: PathGrid = system.planner.grid(world, m.map_id)
	var goals: Array[Vector2i] = JobWork.goals(world, job, grid, m.cell())
	if goals.is_empty():
		return INF
	var walk_min: float = _walk_minutes(m.cell(), goals[0], tuning)
	var work: float = JobWork.work_minutes(world, job, tuning) / _skill_factor(tuning, m.skill)
	if job.kind != Job.HAUL:
		return walk_min + work
	var drop_goals: Array[Vector2i] = JobWork.goals(world, job, grid, job.cell, 1)
	if drop_goals.is_empty():
		return INF
	var leg2_walk: float = _walk_minutes(job.cell, drop_goals[0], tuning)
	var leg2_work: float = tuning.work_minutes.get(Job.HAUL, 0.5) / _skill_factor(tuning, m.skill)
	return walk_min + leg2_walk + work + leg2_work


## Does [param job] for [param m] in one go: true when it is finished.
static func do_job(world: SimWorld, system: StaffSystem, m: StaffMember, job: Job,
		tuning: StaffTuning) -> bool:
	var reason: String = JobWork.finish(world, job, m)
	if reason == JobWork.CONTINUE:
		m.leg = 1
		var reason2: String = JobWork.finish(world, job, m)
		m.leg = 0
		if reason2.is_empty():
			return true
		reason = reason2
	if reason.is_empty():
		return true
	world.events.push(&"job_failed", job.id, {"staff": m.id, "kind": String(job.kind), "reason": reason})
	system.board.mark_unreachable(job.id, world.tick,
			GameClock.ticks_from_minutes(tuning.unreachable_retry_minutes))
	return false


## The member's current job is released and any carry goes down loose at its tile,
## so the next scan hauls it again (nothing is lost).
static func drop_current_job(system: StaffSystem, world: SimWorld, m: StaffMember) -> void:
	if m.job_id != 0:
		system.board.release(m.job_id)
		m.job_id = 0
	StaffMovement.drop_carry(system, world, m)
	m.path.clear()
	m.path_index = 0
	system.planner.cancel(m.id)
	m.state = StaffMember.IDLE


## Off shift at the step's start: walk to the staff entrance and hide there.
static func go_off_shift(system: StaffSystem, world: SimWorld, m: StaffMember) -> void:
	var entrance: Vector2i = system.entrance(world, m.map_id)
	if entrance.x >= 0:
		m.place_at(entrance)
	m.state = StaffMember.OFF_SHIFT
	m.path.clear()
	m.path_index = 0
	system.planner.cancel(m.id)


## A member mid-transfer finishes it straight away: it appears on the other map.
static func finish_transfer(_system: StaffSystem, world: SimWorld, m: StaffMember) -> void:
	var old: StringName = m.map_id
	m.map_id = m.transfer_to
	m.transfer_to = &""
	m.transfer_left_min = 0.0
	m.place_at(MapDoors.arrival_tile(world, m.map_id, old))
	world.events.push(&"staff_arrived_map", m.id, {"from": String(old), "to": String(m.map_id)})
	m.state = StaffMember.IDLE


## Minutes to walk [param from] to [param to] at `walk_tiles_per_min`.
static func _walk_minutes(from: Vector2i, to: Vector2i, tuning: StaffTuning) -> float:
	var tiles: int = absi(to.x - from.x) + absi(to.y - from.y)
	return float(tiles) / tuning.walk_tiles_per_min


## The work-speed factor of skill [param skill] ([member StaffTuning.skill_speed_step]).
static func _skill_factor(tuning: StaffTuning, skill: int) -> float:
	return 1.0 + tuning.skill_speed_step * maxi(skill - 1, 0)
