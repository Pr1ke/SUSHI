extends GutTest
## M1-06 §8: staff work during a fast-forward, never more than live play would,
## and a member mid-job loses nothing (the carry goes down loose and is hauled again).

var staff: StaffSystem


func _prepare(p_seed: int) -> SimWorld:
	var world: SimWorld = LivestockTestSupport.world_with_tank(p_seed)
	world.step()
	staff = StaffSystem.of(world)
	LivestockTestSupport.stock_salmon(world, LivestockTestSupport.TANK_A)
	LivestockSystem.of(world).tank(_tank_id(world)).feed = 0.0   # the hopper is empty: jobs to do
	StorageSystem.of(world).drop_loose(world, LivestockTestSupport.MAP, Vector2i(10, 12),
			[ItemStack.of(&"feed_pellet", 200)] as Array[ItemStack])
	staff.add_member(world, &"fish_handler", 1, "Mika", LivestockTestSupport.MAP, Vector2i(8, 8))
	return world


func _tank_id(world: SimWorld) -> int:
	return LivestockTestSupport.tank_id_at(world, LivestockTestSupport.TANK_A)


func test_ff_does_no_more_work_than_live() -> void:
	var live: SimWorld = _prepare(11)
	var fast: SimWorld = _prepare(12)
	var tank_live: int = _tank_id(live)
	var tank_fast: int = _tank_id(fast)
	var live_feed_jobs: int = 0
	for i: int in GameClock.ticks_from_minutes(1440.0):
		var before: Array[Job] = StaffSystem.of(live).board.jobs()
		live.step()
		for e: SimEvent in live.events.of_type(&"job_done"):
			for job: Job in before:
				if job.id == e.entity and job.kind == Job.FEED:
					live_feed_jobs += 1
	for i: int in 48:
		fast.fast_forward_step(30.0)
	var ff_feed_jobs: int = StaffSystem.of(fast).ff_jobs_done
	assert_lte(ff_feed_jobs, live_feed_jobs, "fast-forward never does more than live")
	assert_lte(ff_feed_jobs, live_feed_jobs, "fast-forward never does more than live")
	assert_gt(ff_feed_jobs, 0, "and it does some work")
	var fast_fed: bool = LivestockSystem.of(fast).condition_report(fast, tank_fast).get("fed", false)
	var live_fed: bool = LivestockSystem.of(live).condition_report(live, tank_live).get("fed", false)
	assert_true(fast_fed, "the tank is fed")
	assert_true(live_fed, "live too")


func test_ff_respects_shifts() -> void:
	var world: SimWorld = _prepare(13)
	var tank_id: int = _tank_id(world)
	var tank: TankState = LivestockSystem.of(world).tank(tank_id)
	tank.feed = 0.0
	assert_eq(GridTestSupport.run(world, DebugSetTimeCommand.new(19, 0)), "")
	for i: int in 20:      # 19:00 -> 01:00, all off shift
		world.fast_forward_step(30.0)
	var mika: StaffMember = null
	for m: StaffMember in staff.members():
		if m.role == &"fish_handler":
			mika = m
	assert_eq(mika.state, StaffMember.OFF_SHIFT)
	assert_eq(StaffSystem.of(world).ff_jobs_done, 0, "no farm job ran between 19:00 and 05:00")


func test_ff_mid_job_loses_nothing() -> void:
	var world: SimWorld = _prepare(14)
	var mika: StaffMember = null
	for m: StaffMember in staff.members():
		if m.role == &"fish_handler":
			mika = m
	# A haul job from the loose pellets to storage, mid-leg-1 with a crate in hand.
	var storage_id: int = LivestockTestSupport.place(world, &"storage_shelf", Vector2i(12, 6))
	CropTestSupport.run(world, PlantCropCommand.new(LivestockTestSupport.MAP, Vector2i(4, 4), &"rice"))
	var job: Job = Job.make(Job.HAUL, LivestockTestSupport.MAP, 0, Vector2i(10, 12),
			world.content.balance().staff)
	job.payload = {"item": "feed_pellet", "role": "loose", "to": [12, 6], "to_owner": storage_id}
	staff.board.post(job, world.tick)
	var pile: ItemBuffer = StorageSystem.of(world).loose_at(LivestockTestSupport.MAP, Vector2i(10, 12))
	var carried: Array[ItemStack] = Inventory.take(world, pile, &"feed_pellet", world.content.balance().crate_units)
	mika.carry.append_array(carried)
	mika.job_id = job.id
	mika.leg = 1
	staff.board.reserve(job.id, mika.id)
	var before: int = _rice_total(world)
	world.fast_forward_step(30.0)
	assert_eq(_rice_total(world), before, "the rice total is unchanged")
	assert_eq(mika.carry.size(), 0, "the carry went down, not into the void")


## Every rice unit of the world: every buffer plus every carried stack.
func _rice_total(world: SimWorld) -> int:
	var total: int = 0
	for buffer: ItemBuffer in Inventory.all_buffers(world):
		total += buffer.count(&"rice")
	for m: StaffMember in staff.members():
		for stack: ItemStack in m.carry:
			if stack.item == &"rice":
				total += stack.qty
	return total
