extends GutTest
## M1-06 §8: staff work their shift hours, walk to the staff entrance afterwards
## and stay hidden ([constant StaffMember.OFF_SHIFT]) until the next shift; the
## Owner has no shift; a job in progress is finished first.

var world: SimWorld
var staff: StaffSystem


func before_each() -> void:
	world = NewGame.create_world(5)
	world.step()
	staff = StaffSystem.of(world)


func _hire(index: int) -> StaffMember:
	assert_eq(GridTestSupport.run(world, HireStaffCommand.new(index)), "")
	return staff.members()[staff.members().size() - 1]


func _ticks(minutes: float) -> void:
	for i: int in GameClock.ticks_from_minutes(minutes):
		world.step()


func _set_time(hour: int, minute: int) -> void:
	assert_eq(GridTestSupport.run(world, DebugSetTimeCommand.new(hour, minute)), "")


func _farm_staff() -> StaffMember:
	for m: StaffMember in staff.members():
		if m.home_map == NewGame.FARM:
			return m
	return null


func test_farm_staff_leave_after_their_shift_and_return() -> void:
	var mika: StaffMember = _hire(0)
	assert_eq(mika.shift_start, 360, "the farm shift starts at 06:00")
	assert_eq(mika.shift_end, 1080, "the farm shift ends at 18:00")
	_set_time(17, 50)
	_ticks(45.0)     # 17:50 -> 18:35, past the shift
	assert_eq(mika.state, StaffMember.OFF_SHIFT)
	assert_eq(mika.cell(), Vector2i(60, 131), "she walked to the staff entrance")
	assert_has(staff.everyone_on(NewGame.FARM), mika, "still on the map, hidden")
	assert_false(staff.members_on(NewGame.FARM).has(mika))
	# The next morning she is back at the entrance.
	for i: int in GameClock.ticks_from_minutes(720.0):
		world.step()
		if mika.state != StaffMember.OFF_SHIFT:
			break
	assert_eq(mika.state, StaffMember.IDLE)
	assert_eq(mika.cell(), Vector2i(60, 131))
	assert_has(staff.members_on(NewGame.FARM), mika)


func test_restaurant_shift_follows_opening_hours() -> void:
	var aiko: StaffMember = _hire(3)
	assert_eq(aiko.shift_start, 600, "10:00 = the first opening minute minus the margin")
	assert_eq(aiko.shift_end, 1380, "23:00 = the last closing minute plus the margin")
	var window: TimeWindow = StaffShifts.restaurant_shift(world, world.content.balance().staff)
	assert_eq(window.start_minute, 600)
	assert_eq(window.end_minute, 1380)


func test_the_owner_has_no_shift() -> void:
	var the_owner: StaffMember = staff.owner()
	assert_not_null(the_owner)
	assert_true(the_owner.is_on_shift(0), "the Owner is always on")
	assert_true(the_owner.is_on_shift(1439))
	_set_time(3, 0)
	_ticks(1.0)
	assert_not_null(staff.owner())
	assert_has(staff.members_on(the_owner.map_id), the_owner, "the Owner is still there at 03:00")


func test_a_job_in_progress_is_finished_before_leaving() -> void:
	var world_with_tank: SimWorld = LivestockTestSupport.world_with_tank()
	world_with_tank.step()
	staff = StaffSystem.of(world_with_tank)
	LivestockTestSupport.stock_salmon(world_with_tank, LivestockTestSupport.TANK_A)
	var tank_id: int = LivestockTestSupport.tank_id_at(world_with_tank, LivestockTestSupport.TANK_A)
	var tank: TankState = LivestockSystem.of(world_with_tank).tank(tank_id)
	tank.feed = 0.0
	staff.board.post(Job.make(Job.HARVEST_TANK, LivestockTestSupport.MAP, tank_id,
			LivestockTestSupport.TANK_A, world_with_tank.content.balance().staff), world_with_tank.tick)
	var mika: StaffMember = staff.add_member(world_with_tank, &"fish_handler", 1, "Mika",
			LivestockTestSupport.MAP, Vector2i(6, 6))
	mika.shift_end = world_with_tank.clock.minute_of_day_whole() + 3   # ends mid-job
	var finished: int = 0
	for i: int in GameClock.ticks_from_minutes(60.0):
		world_with_tank.step()
		finished += world_with_tank.events.of_type(&"job_done").size()
		if finished > 0:
			break
	assert_gt(finished, 0, "the harvest job ran to the end although the shift ended")
	# Walking to the staff entrance takes a moment; she ends up hidden.
	for i: int in GameClock.ticks_from_minutes(120.0):
		world_with_tank.step()
		if mika.state == StaffMember.OFF_SHIFT:
			break
	assert_eq(mika.state, StaffMember.OFF_SHIFT, "and she went off shift afterwards")
