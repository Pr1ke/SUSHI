class_name StaffTransfer
extends RefCounted
## The map transfer of a staff member (M1-06, design M1-06 §5): the Owner walks
## to a door, passes through it (hidden for [member StaffTuning.map_transfer_minutes]
## game minutes) and appears on the other side. Ordinary staff never change maps
## (GDD §11), so only [member StaffMember.is_owner] members transfer. Static
## helpers called by [class StaffSystem]; pushed events: `staff_left_map`
## (entity = member id, data `{"from", "to"}`) when the transfer starts and
## `staff_arrived_map` (entity = member id, data `{"from", "to"}`) when it ends.


## Counts the transfer down; at 0 the member appears on [member StaffMember.transfer_to]
## ([method MapDoors.arrival_tile]) and carries on: to the job when it is on that
## map, to the next hop otherwise, or home (IDLE) when it has no job.
static func step(system: StaffSystem, world: SimWorld, m: StaffMember, _tuning: StaffTuning, dt_min: float) -> void:
	m.transfer_left_min -= dt_min
	if m.transfer_left_min > 0.0:
		return
	var old: StringName = m.map_id
	m.map_id = m.transfer_to
	m.transfer_to = &""
	m.place_at(MapDoors.arrival_tile(world, m.map_id, old))
	world.events.push(&"staff_arrived_map", m.id, {"from": String(old), "to": String(m.map_id)})
	var work: Job = system.board.job(m.job_id)
	if work != null:
		if work.map_id == m.map_id:
			system.request(world, m)          # walk to the job's goals on this map
		else:
			var hop: StringName = MapDoors.next_hop(world, m.map_id, work.map_id)
			system.begin_transfer(world, m, hop)   # interior to interior: two transfers via outdoor
	elif m.map_id == m.home_map:
		m.state = StaffMember.IDLE
	else:
		system.begin_transfer(world, m, MapDoors.next_hop(world, m.map_id, m.home_map))


## The Owner heads home through the door: one hop toward [member StaffMember.home_map]
## ([method MapDoors.next_hop]) by walking to the exit tile ([method MapDoors.exit_tile]).
## With no door the Owner stays where it is.
static func go_home(system: StaffSystem, world: SimWorld, m: StaffMember) -> void:
	var hop: StringName = MapDoors.next_hop(world, m.map_id, m.home_map)
	var exit: Vector2i = MapDoors.exit_tile(world, m.map_id, hop)
	if exit == Vector2i(-1, -1):
		return
	system.begin_transfer(world, m, hop)


## The member reached the end of a jobless path: with a transfer pending the door
## countdown starts, otherwise the member is idle where it stands.
static func arrive_end(system: StaffSystem, world: SimWorld, m: StaffMember) -> void:
	if not m.transfer_to.is_empty():
		arrive_home(system, world, m, m.transfer_to, world.content.balance().staff)
		return
	m.state = StaffMember.IDLE
	if not StaffShifts.is_on_shift(m, world.clock.minute_of_day_whole()):
		StaffShifts.step_off_after_job(system, world, m)   # the walk home from a shift ended


## StaffTransfer.arrive_home: the countdown starts here and the member is hidden
## from this tick on ([method StaffTransfer.step] moves it at 0).
static func arrive_home(_system: StaffSystem, world: SimWorld, m: StaffMember, to_map: StringName,
		tuning: StaffTuning) -> void:
	var from: StringName = m.map_id
	m.state = StaffMember.TRANSFER
	m.transfer_left_min = tuning.map_transfer_minutes
	world.events.push(&"staff_left_map", m.id, {"from": String(from), "to": String(to_map)})


## True when the Owner is idle on a map away from home, has no open clicked job
## anywhere and nothing to do on this map: it heads home through the door.
static func should_return_home(system: StaffSystem, _world: SimWorld, m: StaffMember) -> bool:
	return m.is_owner() and m.state == StaffMember.IDLE and m.map_id != m.home_map \
			and not system.board.has_open_clicked() \
			and system.board.best_for(m.id, m.role, true, m.map_id, m.cell()) == null
