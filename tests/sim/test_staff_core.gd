extends GutTest
## M1-06: staff members do jobs on their own map. The Owner from the new game,
## clicked jobs first for the Owner, one job per member, unreachable jobs skipped
## and flagged, the path request cap, walking speed, skill and wages. Jobs are
## posted straight onto the board with Job.make; cells on land (x >= 4) so a
## member can stand on the job cell itself.

var world: SimWorld
var staff: StaffSystem
var tuning: StaffTuning


func before_each() -> void:
	world = GridTestSupport.small_world()
	staff = StaffSystem.of(world)
	tuning = world.content.balance().staff


## Adds a member and returns it.
func _member(role: StringName, cell: Vector2i, skill: int = 1, who: String = "Staff") -> StaffMember:
	return staff.add_member(world, role, skill, who, GridTestSupport.MAP, cell)


## Posts one job of [param kind] at [param cell] through the real board.
func _post(kind: StringName, cell: Vector2i, owner_only: bool = false, target: int = 0) -> int:
	return staff.board.post(Job.make(kind, GridTestSupport.MAP, target, cell, tuning, owner_only), world.tick)


## Steps [param n] ticks, collecting every event of [param type].
func _step(n: int, type: StringName = &"") -> Array[SimEvent]:
	var found: Array[SimEvent] = []
	for i: int in n:
		world.step()
		if type.is_empty():
			continue
		found.append_array(world.events.of_type(type))
	return found


## How many ticks [param member] spends in [param state] over [param n] ticks.
func _ticks_in(member: StaffMember, n: int, state: StringName) -> int:
	var count: int = 0
	for i: int in n:
		if member.state == state:
			count += 1
		world.step()
	return count


func test_new_game_has_the_owner_at_the_farm_gate() -> void:
	var fresh: SimWorld = NewGame.create_world(2)
	var the_owner: StaffMember = StaffSystem.of(fresh).owner()
	assert_not_null(the_owner, "the new game creates the Owner")
	assert_eq(the_owner.role, StaffMember.OWNER)
	assert_eq(the_owner.map_id, NewGame.FARM)
	assert_eq(the_owner.cell(), Vector2i(60, 131), "the farm gate")
	assert_eq(StaffSystem.of(fresh).daily_wages(fresh), 0, "the Owner draws no wage")
	assert_eq(StaffSystem.of(fresh).members().size(), 1)


func test_the_owner_does_clicked_jobs_first() -> void:
	var the_owner: StaffMember = _member(StaffMember.OWNER, Vector2i(8, 8), 5, "Owner")
	var auto: int = _post(Job.FEED, Vector2i(9, 8))
	var clicked: int = _post(Job.FEED, Vector2i(14, 14), true, 77)
	assert_ne(auto, clicked)
	var started: Array[SimEvent] = _step(60, &"job_started")
	assert_gt(started.size(), 0, "the Owner takes a job")
	var entity_id: int = started[0].entity
	assert_eq(entity_id, clicked, "the clicked job runs first")
	assert_eq(DataRead.as_int(started[0].data.get("staff")), the_owner.id)
	assert_eq(DataRead.as_string_name(started[0].data.get("kind")), Job.FEED)


func test_two_staff_never_take_the_same_job() -> void:
	var a: StaffMember = _member(&"fish_handler", Vector2i(8, 8))
	var b: StaffMember = _member(&"fish_handler", Vector2i(9, 9))
	_post(Job.FEED, Vector2i(12, 12))
	_step(10)
	var holders: int = 0
	for m: StaffMember in staff.members():
		if m.job_id != 0:
			holders += 1
	assert_eq(holders, 1, "one job, one member")
	_post(Job.FEED, Vector2i(13, 12))
	_step(10)
	assert_ne(a.job_id, b.job_id, "the two members hold different jobs")
	assert_ne(a.job_id, 0)
	assert_ne(b.job_id, 0)


func test_unreachable_jobs_are_skipped_and_flagged() -> void:
	var m: StaffMember = _member(&"porter", Vector2i(8, 8))
	_post(Job.HAUL, Vector2i(0, 5))                  # shallow water: nobody can stand there
	var events: Array[SimEvent] = _step(10, &"job_unreachable")
	assert_eq(events.size(), 1, "the unreachable job is reported once")
	assert_eq(DataRead.as_string_name(DataRead.as_string(events[0].data.get("kind"))), String(Job.HAUL))
	assert_true(m.alert, "the member is flagged")
	assert_eq(m.state, StaffMember.IDLE)
	assert_eq(staff.board.size(), 0, "the job is off the board (and cooling down)")
	_post(Job.HAUL, Vector2i(10, 10))
	_step(10)
	assert_false(m.alert, "the next job clears the alert")
	assert_eq(staff.planner.queue_size(), 0, "nothing is left waiting for a path")


func test_path_requests_stay_under_the_cap() -> void:
	for i: int in 30:
		_member(&"porter", Vector2i(4, 8))
	for x: int in range(4, 14):
		for y: int in range(10, 13):
			_post(Job.HAUL, Vector2i(x, y))
	assert_eq(staff.board.size(), 30)
	var peak: int = 0
	var over: int = 0
	for i: int in 40:
		world.step()
		peak = maxi(peak, staff.planner.served_last_tick)
		if staff.planner.served_last_tick > tuning.path_requests_per_tick:
			over += 1
	assert_eq(over, 0, "the cap holds")
	assert_eq(peak, tuning.path_requests_per_tick, "the cap is used")
	var waiting: int = 0
	for m: StaffMember in staff.members():
		if m.state == StaffMember.WAITING_PATH:
			waiting += 1
	assert_eq(waiting, 0, "every member got a path or a verdict")


func test_walking_speed_matches_the_data() -> void:
	var m: StaffMember = _member(&"porter", Vector2i(4, 10))
	_post(Job.HAUL, Vector2i(12, 10))               # 8 tiles east
	var walking: int = _ticks_in(m, 200, StaffMember.WALKING)
	var expected: int = ceili(8.0 / (tuning.walk_tiles_per_min * GameClock.TICK_MINUTES))
	assert_eq(walking, expected)
	assert_true(absi(walking - expected) <= 1, "%d ticks for 8 tiles at %.2f tiles/min"
			% [walking, tuning.walk_tiles_per_min])
	assert_eq(m.cell(), Vector2i(12, 10), "it arrived on the job cell")


func test_a_building_placed_on_the_goal_tile_makes_the_member_replan() -> void:
	# M1-06 review fix: a path cell that stopped being walkable (here: the goal
	# cell itself, covered by a new shelf) makes the member re-plan instead of
	# walking into the building. The haul then fails at the end (no payload);
	# that is expected here.
	var grid: WorldGrid = world.map(GridTestSupport.MAP)
	grid.set_plot_owned(grid.plot_of(12, 10), true)   # the shelf needs owned land
	assert_true(grid.is_plot_owned(grid.plot_of(12, 10)) and grid.is_tile_owned(12, 10),
			"the plot holding the goal tile is owned")
	var m: StaffMember = _member(&"porter", Vector2i(4, 10))
	var goal: Vector2i = Vector2i(12, 10)
	_post(Job.HAUL, goal)                    # target_id 0, walkable cell: goals == [goal]
	for i: int in 25:                       # halfway along the 8 tiles
		world.step()
	assert_eq(m.state, StaffMember.WALKING, "it is still on the way")
	var placed: String = GridTestSupport.run(world, PlaceStructureCommand.new(GridTestSupport.MAP,
			&"storage_shelf", goal))
	assert_eq(placed, "", "the shelf goes up on the goal tile")
	var structure: PlacedStructure = null
	if placed.is_empty():
		structure = world.map(GridTestSupport.MAP).structure(
				world.map(GridTestSupport.MAP).occupant(WorldGrid.Layer.BUILDING, goal.x, goal.y))
	assert_ne(structure, null)
	var shelf: Rect2i = Rect2i()
	if structure != null:
		shelf = structure.rect()
	var never_on_shelf: bool = true
	var worked_next_to_it: bool = false
	for i: int in 150:
		if shelf.has_point(m.cell()):
			never_on_shelf = false
		if m.state == StaffMember.WORKING \
				and absi(m.cell().x - goal.x) + absi(m.cell().y - goal.y) == 1:
			worked_next_to_it = true
		world.step()
	assert_true(never_on_shelf, "the member never steps onto the shelf")
	assert_true(worked_next_to_it, "it re-plans and works on a tile next to the shelf")


func test_skill_makes_work_faster() -> void:
	# One feed job per member, in its own world: the job's cell is where its member
	# stands, so the path is one cell and only the work time is counted.
	var slow_ticks: int = _work_ticks(&"fish_handler", Vector2i(6, 10), 1)
	var fast_ticks: int = _work_ticks(&"fish_handler", Vector2i(6, 10), 5)
	var dt: float = GameClock.TICK_MINUTES
	var base: float = tuning.work_minutes.get(Job.FEED, 1.0)
	var slow_expected: int = ceili(base / dt)
	var fast_expected: int = ceili(base / (1.0 + tuning.skill_speed_step * 4.0) / dt)
	assert_true(absi(slow_ticks - slow_expected) <= 1, "skill 1: %d of ~%d" % [slow_ticks, slow_expected])
	assert_true(absi(fast_ticks - fast_expected) <= 1, "skill 5: %d of ~%d" % [fast_ticks, fast_expected])


## A fresh world with one member of [param role] and [param skill] on [param cell],
## one feed job on that cell, and the ticks it spends working.
func _work_ticks(role: StringName, cell: Vector2i, skill: int) -> int:
	world = GridTestSupport.small_world()
	staff = StaffSystem.of(world)
	tuning = world.content.balance().staff
	var m: StaffMember = _member(role, cell, skill)
	_post(Job.FEED, cell)
	return _ticks_in(m, 200, StaffMember.WORKING)


func test_a_clicked_feed_job_feeds_the_tank() -> void:
	world = LivestockTestSupport.world_with_tank()
	staff = StaffSystem.of(world)
	LivestockTestSupport.stock_salmon(world, LivestockTestSupport.TANK_A)
	LivestockTestSupport.place(world, &"storage_shelf", Vector2i(12, 12))
	StorageTestSupport.put(world, Vector2i(12, 12), &"feed_pellet", 40)
	var tank_id: int = LivestockTestSupport.tank_id_at(world, LivestockTestSupport.TANK_A)
	var tank: TankState = LivestockSystem.of(world).tank(tank_id)
	tank.feed = 0.0
	var the_owner: StaffMember = staff.add_member(world, StaffMember.OWNER, 5, "Owner",
			LivestockTestSupport.MAP, Vector2i(8, 8))
	assert_eq(GridTestSupport.run(world, QueueOwnerJobCommand.new(LivestockTestSupport.MAP, Job.FEED,
			tank_id, LivestockTestSupport.TANK_A)), "", "the click is accepted")
	var done: int = 0
	for i: int in 600:
		world.step()
		done += world.events.of_type(&"job_done").size()
	assert_eq(done, 1, "the Owner fed the tank")
	assert_gt(tank.feed, 0.0, "the tank has feed")
	assert_eq(staff.board.size(), 0, "the board is empty")
	assert_eq(the_owner.state, StaffMember.IDLE)


func test_daily_wages_feed_the_economy() -> void:
	var handler: StaffMember = _member(&"fish_handler", Vector2i(8, 8), 1, "Hana")
	var cook: StaffMember = _member(&"cook", Vector2i(9, 8), 2, "Ren")
	var expected: int = world.content.balance().wage_for(&"fish_handler", handler.skill) \
			+ world.content.balance().wage_for(&"cook", cook.skill)
	assert_eq(staff.daily_wages(world), expected)
	assert_eq(EconomySystem.total_daily_wages(world), expected, "the economy sees the wages")
