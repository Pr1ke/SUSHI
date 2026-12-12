class_name StaffShifts
extends RefCounted
## Shift hours of the staff (M1-06, design §8): who works when, and what happens
## at the end and at the start of a shift. The Owner has no shift and is always
## on. Static helpers called by [class StaffSystem]; a member's hours are
## [member StaffMember.shift_start] and [member StaffMember.shift_end], in minutes
## of the day, and the hidden state is [constant StaffMember.OFF_SHIFT].

## Minutes of one game day.
const MINUTES_PER_DAY: int = GameClock.HOURS_PER_DAY * 60


## The shift of a member that belongs on [param map_id]: the farm window for an
## outdoor map, the restaurant's opening hours plus the tuning margin for an
## interior one. A fresh window; callers may change it.
static func shift_of(world: SimWorld, _m: StaffMember, map_id: StringName) -> TimeWindow:
	var tuning: StaffTuning = world.content.balance().staff
	var grid: WorldGrid = world.map(map_id)
	if grid != null and grid.kind == WorldGrid.KIND_INTERIOR:
		return restaurant_shift(world, tuning)
	var window: TimeWindow = TimeWindow.new()
	window.start_minute = tuning.farm_shift.start_minute
	window.end_minute = tuning.farm_shift.end_minute
	return window


## The shift of [param m] on its own [member StaffMember.map_id].
static func shift_for_map(world: SimWorld, m: StaffMember) -> TimeWindow:
	return shift_of(world, m, m.map_id)


## An interior map's hours: the first opening minute minus
## [member StaffTuning.restaurant_shift_margin_minutes] to the last closing minute
## plus the margin (10:00-23:00 with the M1 data).
static func restaurant_shift(world: SimWorld, tuning: StaffTuning) -> TimeWindow:
	var window: TimeWindow = TimeWindow.new()
	var windows: Array[TimeWindow] = world.content.balance().opening_hours
	if windows.is_empty():
		return window
	var first: int = windows[0].start_minute
	var last: int = windows[0].end_minute
	for other: TimeWindow in windows:
		first = mini(first, other.start_minute)
		last = maxi(last, other.end_minute)
	window.start_minute = maxi(first - tuning.restaurant_shift_margin_minutes, 0)
	window.end_minute = mini(last + tuning.restaurant_shift_margin_minutes, GameClock.HOURS_PER_DAY * 60)
	return window


## Sets [param m]'s hours from its home map. Called by
## [method StaffSystem.add_member].
static func assign_shift(world: SimWorld, m: StaffMember) -> void:
	var window: TimeWindow = shift_for_map(world, m)
	m.shift_start = window.start_minute
	m.shift_end = window.end_minute


## True when [param m] is at work at [param minute_of_day] (0..1439):
## [method StaffShifts.is_on_shift] on the member itself.
static func is_on_shift(m: StaffMember, minute_of_day: int) -> bool:
	return m.is_on_shift(minute_of_day)


## One member's shift step at the start of its tick. Returns true when the member
## is handled here and the normal state machine must not run:
## - on shift while hidden: it reappears at its home entrance, IDLE;
## - off shift mid-job or mid-transfer: false, the job or the transfer finishes first;
## - off shift, standing at the staff entrance: [constant StaffMember.OFF_SHIFT];
## - off shift and idle elsewhere: it asks for a path to its entrance.
static func step(system: StaffSystem, world: SimWorld, m: StaffMember) -> bool:
	var minute_of_day: int = world.clock.minute_of_day_whole()
	if is_on_shift(m, minute_of_day):
		if m.state == StaffMember.OFF_SHIFT:
			step_on(system, world, m)
			return true
		return false
	if m.job_id != 0 or m.state == StaffMember.TRANSFER:
		return false
	var entrance: Vector2i = system.entrance(world, m.map_id)
	if entrance.x < 0:
		return false
	if m.cell() == entrance:
		m.state = StaffMember.OFF_SHIFT
		m.path.clear()
		m.path_index = 0
		system.planner.cancel(m.id)
		return true
	if m.state == StaffMember.IDLE:
		system.request_cell(world, m, entrance)
		return true
	return false


## A member walks to its entrance and disappears here
## ([constant StaffMember.OFF_SHIFT]) until its shift starts again.
static func step_off_after_job(system: StaffSystem, world: SimWorld, m: StaffMember) -> void:
	if m.is_owner():
		return
	var entrance: Vector2i = system.entrance(world, m.map_id)
	if entrance.x < 0:
		return
	if m.cell() == entrance:
		m.state = StaffMember.OFF_SHIFT
		m.path.clear()
		m.path_index = 0
		system.planner.cancel(m.id)
		return
	system.request_cell(world, m, entrance)


## A hidden member reappears at the staff entrance of its home map (IDLE).
static func step_on(system: StaffSystem, world: SimWorld, m: StaffMember) -> void:
	var entrance: Vector2i = system.entrance(world, m.home_map)
	if entrance.x < 0:
		entrance = system.entrance(world, m.map_id)
	if entrance.x >= 0:
		m.map_id = m.home_map
		m.transfer_to = &""
		m.place_at(entrance)
	m.state = StaffMember.IDLE
