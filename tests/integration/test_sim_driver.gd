extends GutTest
## SimDriver with injected frame deltas: speeds keep game time exact (4x runs 4x
## as fast over 60 s, within 1%), pause, commands, alpha, the per-frame event
## batch and sim_behind. The driver under test is not in the tree, so its own
## _process never runs; the test calls advance_frame() itself.

const SimDriverScript := preload("res://src/app/sim_driver.gd")


func _make_driver(speed: float) -> SimDriverScript:
	var driver: SimDriverScript = SimDriverScript.new()
	autofree(driver)
	var world: SimWorld = SimWorld.new(1)
	world.add_system(CounterSystem.new())
	driver.set_world(world)
	driver.set_speed(speed)
	return driver


## Game minutes that pass while [param frame_deltas] are fed to a driver at [param speed].
func _game_minutes(speed: float, frame_deltas: Array[float]) -> float:
	var driver: SimDriverScript = _make_driver(speed)
	var start: float = driver.world.clock.total_minutes()
	for delta: float in frame_deltas:
		driver.advance_frame(delta)
	return driver.world.clock.total_minutes() - start


func _steady_frames(fps: float, seconds: float) -> Array[float]:
	var frames: Array[float] = []
	for i: int in roundi(fps * seconds):
		frames.append(1.0 / fps)
	return frames


## Frame times between 5 and 40 ms (seeded), summing to exactly [param seconds].
func _jittery_frames(seconds: float) -> Array[float]:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4242
	var frames: Array[float] = []
	var total: float = 0.0
	while total < seconds:
		var delta: float = minf(rng.randf_range(0.005, 0.040), seconds - total)
		frames.append(delta)
		total += delta
	return frames


func test_4x_advances_game_time_4x_as_fast_over_60_seconds() -> void:
	var frames: Array[float] = _steady_frames(60.0, 60.0)
	var at_1x: float = _game_minutes(1.0, frames)
	var at_4x: float = _game_minutes(4.0, frames)
	# 60 s at 1x is 600 ticks = 72 game minutes.
	assert_almost_eq(at_1x, 72.0, 72.0 * 0.01)
	assert_almost_eq(at_4x, 288.0, 288.0 * 0.01)
	var ratio: float = at_4x / at_1x
	gut.p("60 s at 60 fps: 1x = %.2f game min, 4x = %.2f game min, ratio %.4f" % [at_1x, at_4x, ratio])
	assert_almost_eq(ratio, 4.0, 4.0 * 0.01, "4x runs 4x as fast within 1%")


func test_4x_keeps_time_with_uneven_frame_times() -> void:
	var frames: Array[float] = _jittery_frames(60.0)
	var at_4x: float = _game_minutes(4.0, frames)
	gut.p("60 s of jittery frames (%d frames) at 4x = %.2f game min" % [frames.size(), at_4x])
	assert_almost_eq(at_4x, 288.0, 288.0 * 0.01)


func test_2x_and_20_fps_keep_time() -> void:
	assert_almost_eq(_game_minutes(2.0, _steady_frames(60.0, 60.0)), 144.0, 1.44)
	assert_almost_eq(_game_minutes(4.0, _steady_frames(20.0, 60.0)), 288.0, 2.88, "20 fps (unfocused cap)")


func test_ticks_advanced_batches_the_events_of_a_frame() -> void:
	var driver: SimDriverScript = _make_driver(1.0)
	var batches: Array = []
	driver.ticks_advanced.connect(func(ticks: int, events: Array[SimEvent]) -> void:
		batches.append([ticks, events]))
	assert_eq(driver.advance_frame(0.25), 2)
	assert_eq(batches.size(), 1, "one emission per frame")
	var batch: Array = batches[0]
	var batch_ticks: int = batch[0]
	var batch_events: Array[SimEvent] = batch[1]
	assert_eq(batch_ticks, 2)
	var ticks_seen: Array[int] = []
	for e: SimEvent in batch_events:
		if e.type == CounterSystem.EVENT_TICKED:
			ticks_seen.append(e.tick)
	assert_eq(ticks_seen, [0, 1] as Array[int], "events of both ticks, in order")
	assert_true(driver.world.events.is_empty(), "the driver drained the world's queue")
	assert_eq(driver.advance_frame(0.01), 0)
	assert_eq(batches.size(), 1, "no emission when no tick ran")


func test_push_command_applies_on_the_next_tick() -> void:
	var driver: SimDriverScript = _make_driver(1.0)
	driver.push_command(CounterAddCommand.new(3))
	var counter: CounterSystem = driver.world.system(CounterSystem.ID) as CounterSystem
	assert_eq(counter.value, 0)
	driver.advance_frame(0.1)
	assert_eq(counter.value, 3)


func test_pause_stops_time_and_keeps_speed() -> void:
	var driver: SimDriverScript = _make_driver(4.0)
	driver.advance_frame(0.0125)   # half a tick at 4x
	var alpha: float = driver.alpha
	assert_almost_eq(alpha, 0.5, 1e-9)
	driver.set_paused(true)
	var clock_before: int = driver.world.clock.ticks
	assert_eq(driver.advance_frame(5.0), 0)
	assert_eq(driver.world.clock.ticks, clock_before)
	assert_eq(driver.alpha, alpha, "alpha frozen while paused")
	assert_eq(driver.effective_speed(), 0.0)
	driver.toggle_pause()
	assert_eq(driver.effective_speed(), 4.0, "resumes at the previous speed")


func test_set_speed_clamps_and_signals() -> void:
	var driver: SimDriverScript = _make_driver(1.0)
	watch_signals(driver)
	driver.set_speed(2.0)
	assert_signal_emitted_with_parameters(driver, "speed_changed", [2.0, false])
	driver.set_speed(1000.0)
	assert_eq(driver.speed, SimDriverScript.MAX_SPEED)
	driver.set_speed(0.0)
	assert_true(driver.paused, "speed 0 pauses")
	assert_eq(driver.speed, SimDriverScript.MAX_SPEED, "and keeps the last speed")


func test_sim_behind_caps_ticks_per_frame() -> void:
	var driver: SimDriverScript = _make_driver(64.0)   # 640 ticks/s: 10.7 per frame at 60 fps
	watch_signals(driver)
	for i: int in 30:
		assert_eq(driver.advance_frame(1.0 / 60.0), 8)
	assert_true(driver.is_behind())
	assert_signal_emitted_with_parameters(driver, "sim_behind_changed", [true])
	driver.set_speed(1.0)
	for i: int in 5:
		driver.advance_frame(1.0 / 60.0)
	assert_false(driver.is_behind())
	assert_signal_emitted_with_parameters(driver, "sim_behind_changed", [false])


func test_set_world_resets_the_stepper() -> void:
	var driver: SimDriverScript = _make_driver(1.0)
	driver.advance_frame(0.05)
	watch_signals(driver)
	var fresh: SimWorld = SimWorld.new(2)
	driver.set_world(fresh)
	assert_same(driver.world, fresh)
	assert_eq(driver.alpha, 0.0)
	assert_signal_emitted(driver, "world_changed")


func test_autoload_is_registered_and_running() -> void:
	var autoload: String = str(ProjectSettings.get_setting("autoload/SimDriver"))
	assert_eq(autoload, "*res://src/app/sim_driver.gd")
	var live: SimDriverScript = get_tree().root.get_node_or_null("SimDriver") as SimDriverScript
	assert_not_null(live, "SimDriver autoload exists")
	if live != null:
		assert_not_null(live.world, "it created a world at startup")
		assert_eq(live.process_priority, -1000, "processes before views")
