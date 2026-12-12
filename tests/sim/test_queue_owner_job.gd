extends GutTest
## M1-06: QueueOwnerJobCommand. The Owner's click gives the instant command's
## reason when the job can't be done, queues an owner_only job otherwise,
## dedupes double clicks, rejects unknown kinds and round-trips its args.

const MAP: StringName = &"test"

var world: SimWorld
var tank: int


func before_each() -> void:
	world = LivestockTestSupport.world_with_tank()
	tank = LivestockTestSupport.tank_id_at(world, LivestockTestSupport.TANK_A)


func _board() -> JobBoard:
	return StaffSystem.of(world).board


func _click() -> QueueOwnerJobCommand:
	return QueueOwnerJobCommand.new(MAP, Job.FEED, tank, LivestockTestSupport.TANK_A)


func test_clicking_an_empty_tank_gives_the_tank_reason() -> void:
	var reason: String = GridTestSupport.run(world, _click())
	assert_eq(reason, "The tank is empty")
	assert_eq(_board().size(), 0)


func test_clicking_a_full_hopper_is_rejected_and_an_empty_one_queues() -> void:
	LivestockTestSupport.stock_salmon(world, LivestockTestSupport.TANK_A)   # fills the hopper
	assert_eq(GridTestSupport.run(world, _click()), "The feed hopper is full")
	assert_eq(_board().size(), 0)
	LivestockSystem.of(world).tank(tank).feed = 0.0   # drains the hopper (the pellets left in the
	world.step()                                     # pile cover it, so the feed can happen)
	StorageSystem.of(world).drop_loose(world, MAP, LivestockTestSupport.FEED_PILE,
			[ItemStack.of(&"feed_pellet", 40)] as Array[ItemStack])   # fresh pellets (the pile was eaten)
	assert_eq(GridTestSupport.run(world, _click()), "")
	assert_eq(_board().size(), 1)
	var job: Job = _board().jobs()[0]
	assert_true(job.owner_only)
	assert_eq(job.priority, 100)
	assert_eq(job.role, &"fish_handler")
	assert_eq(world.events.of_type(&"job_queued").size(), 1)
	var queued: SimEvent = world.events.of_type(&"job_queued")[0]
	assert_eq(queued.entity, job.id)
	assert_eq(DataRead.as_string(queued.data.get("kind")), String(Job.FEED))


func test_double_click_queues_one_job() -> void:
	LivestockTestSupport.stock_salmon(world, LivestockTestSupport.TANK_A)
	LivestockSystem.of(world).tank(tank).feed = 0.0   # drains the hopper so the feed fits
	world.step()
	StorageSystem.of(world).drop_loose(world, MAP, LivestockTestSupport.FEED_PILE,
			[ItemStack.of(&"feed_pellet", 40)] as Array[ItemStack])   # fresh pellets (the pile was eaten)
	assert_eq(GridTestSupport.run(world, _click()), "")
	assert_eq(GridTestSupport.run(world, _click()), "")
	assert_eq(_board().size(), 1)


func test_unknown_kind_is_rejected() -> void:
	var reason: String = GridTestSupport.run(world, QueueOwnerJobCommand.new(MAP, Job.COOK, tank, Vector2i.ZERO))
	assert_true(reason.begins_with("Unknown job"), "got: %s" % reason)


func test_command_round_trips_through_args() -> void:
	var original: QueueOwnerJobCommand = QueueOwnerJobCommand.new(MAP, Job.PLANT, 0, Vector2i(62, 120), &"rice")
	var copy: QueueOwnerJobCommand = QueueOwnerJobCommand.new()
	copy.args_from_dict(original.args_to_dict())
	assert_eq(copy.args_to_dict(), original.args_to_dict())
