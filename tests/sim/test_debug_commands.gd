extends GutTest
## M0-11: the debug sim commands behind the console ([DebugSetCoinsCommand],
## [DebugSetTimeCommand]), [SimAdvance] (console ff) and the debug-speed cap of
## [TickAccumulator]. Debug changes go through commands, so logs replay them.


func _world() -> SimWorld:
	return NewGame.create_world(7)


func _events_of(world: SimWorld, type: StringName) -> Array[SimEvent]:
	return world.events.of_type(type)


func test_set_coins_applies_on_the_next_tick() -> void:
	var world: SimWorld = _world()
	world.commands.push(DebugSetCoinsCommand.new(500))
	assert_ne(WalletSystem.balance(world), 500, "nothing changes before the tick")
	world.step()
	assert_eq(WalletSystem.balance(world), 500)
	var changed: Array[SimEvent] = _events_of(world, WalletSystem.EVENT_COINS_CHANGED)
	assert_eq(changed.size(), 1)
	var reason: String = str(changed[0].data.get("reason"))
	assert_eq(reason, "debug_set_coins")
	assert_eq(_events_of(world, CommandSystem.EVENT_APPLIED).size(), 1)


func test_set_coins_rejects_negative_and_walletless_worlds() -> void:
	var world: SimWorld = _world()
	var before: int = WalletSystem.balance(world)
	world.commands.push(DebugSetCoinsCommand.new(-1))
	world.step()
	assert_eq(WalletSystem.balance(world), before)
	assert_eq(_events_of(world, CommandSystem.EVENT_REJECTED).size(), 1)
	assert_ne(DebugSetCoinsCommand.new(5).validate(SimWorld.new(1)), "", "a bare world has no wallet")


func test_set_time_skips_forward_without_simulating() -> void:
	var world: SimWorld = _world()   # day 1, 06:00
	world.commands.push(DebugSetTimeCommand.new(17, 30))
	world.step()
	assert_eq(world.clock.day(), 1)
	assert_eq(world.clock.time_string(), "17:30")
	assert_eq(_events_of(world, ClockSystem.EVENT_HOUR).size(), 0, "skipped hours are not simulated")
	assert_eq(_events_of(world, DebugSetTimeCommand.EVENT_TIME_SET).size(), 1)


func test_set_time_to_an_earlier_time_goes_to_tomorrow() -> void:
	var world: SimWorld = _world()
	world.commands.push(DebugSetTimeCommand.new(5, 0))
	world.step()
	assert_eq(world.clock.day(), 2)
	assert_eq(world.clock.time_string(), "05:00")


func test_set_time_to_the_current_minute_does_nothing() -> void:
	var world: SimWorld = _world()
	var before: int = world.clock.ticks
	world.commands.push(DebugSetTimeCommand.new(6, 0))
	world.step()
	assert_eq(world.clock.ticks, before + 1, "only the normal tick")


func test_set_time_rejects_bad_times() -> void:
	var world: SimWorld = _world()
	assert_ne(DebugSetTimeCommand.new(24, 0).validate(world), "")
	assert_ne(DebugSetTimeCommand.new(3, 60).validate(world), "")
	assert_ne(DebugSetTimeCommand.new(-1, 0).validate(world), "")
	assert_eq(DebugSetTimeCommand.new(23, 59).validate(world), "")


func test_debug_commands_round_trip_through_the_registry() -> void:
	var coins: SimCommand = SimCommand.from_dict(DebugSetCoinsCommand.new(1234).to_dict())
	assert_true(coins is DebugSetCoinsCommand)
	assert_eq((coins as DebugSetCoinsCommand).coins, 1234)
	var data: Dictionary = JSON.parse_string(JSON.stringify(DebugSetTimeCommand.new(8, 15).to_dict()))
	var time: SimCommand = SimCommand.from_dict(data)
	assert_true(time is DebugSetTimeCommand)
	assert_eq((time as DebugSetTimeCommand).hour, 8)
	assert_eq((time as DebugSetTimeCommand).minute, 15)


func test_a_log_with_debug_commands_replays_to_the_same_hash() -> void:
	var command_log: Array[Dictionary] = [
		{"tick": 3, "cmd": DebugSetCoinsCommand.new(42).to_dict()},
		{"tick": 10, "cmd": DebugSetTimeCommand.new(12, 0).to_dict()},
		{"tick": 20, "cmd": DebugSetCoinsCommand.new(9000).to_dict()},
	]
	var hashes: Array[int] = []
	for run: int in 2:
		var world: SimWorld = _world()
		for t: int in 50:
			for entry: Dictionary in command_log:
				if entry["tick"] == t:
					var cmd: Dictionary = entry["cmd"]
					world.commands.push(SimCommand.from_dict(cmd))
			world.step()
		hashes.append(world.state_hash())
	assert_eq(hashes[0], hashes[1])


func test_advance_one_day_coarse_and_live_reach_the_same_clock() -> void:
	var coarse_world: SimWorld = _world()
	var live_world: SimWorld = _world()
	var coarse_events: Array[SimEvent] = []
	var live_events: Array[SimEvent] = []
	assert_eq(SimAdvance.run(coarse_world, 1440.0, true, coarse_events), GameClock.TICKS_PER_DAY)
	assert_eq(SimAdvance.run(live_world, 1440.0, false, live_events), GameClock.TICKS_PER_DAY)
	for world: SimWorld in [coarse_world, live_world]:
		assert_eq(world.clock.day(), 2)
		assert_eq(world.clock.time_string(), "06:00")
		assert_eq(world.tick, GameClock.TICKS_PER_DAY)
	assert_eq(_count(coarse_events, ClockSystem.EVENT_HOUR), 24, "coarse: one hour_started per hour")
	assert_eq(_count(live_events, ClockSystem.EVENT_HOUR), 24, "live: one hour_started per hour")
	assert_eq(_count(coarse_events, ClockSystem.EVENT_DAY), 1)


func test_advance_coarse_steps_the_remainder_tick_by_tick() -> void:
	var world: SimWorld = _world()
	var events: Array[SimEvent] = []
	assert_eq(SimAdvance.coarse_steps(45.0), 1)
	assert_eq(SimAdvance.run(world, 45.0, true, events), 375)
	assert_eq(world.tick, 375)
	assert_eq(world.clock.time_string(), "06:45")
	assert_eq(SimAdvance.run(world, 0.0, true, events), 0, "nothing to do")


func test_advance_applies_queued_commands() -> void:
	var world: SimWorld = _world()
	world.commands.push(DebugSetCoinsCommand.new(77))
	var events: Array[SimEvent] = []
	SimAdvance.run(world, 60.0, true, events)
	assert_eq(WalletSystem.balance(world), 77 - 13, "set, then one hour of running costs (pump 5, fridge 3, export dock 5 — M1-17)")


func test_speed_16_fits_under_the_tick_cap_at_60_fps() -> void:
	# 160 ticks/s is 2.7 per frame at 60 fps, well under the cap of 8 (TECH 3.6).
	# 64x needs 10.7 per frame at 60 fps, so it runs at most 48x there (sim_behind).
	for speed: float in [2.0, 16.0]:
		var acc: TickAccumulator = TickAccumulator.new()
		var ticks: int = 0
		for i: int in 60:
			ticks += acc.advance(1.0 / 60.0, speed)
		assert_almost_eq(float(ticks), 10.0 * speed, 1.0, "%.0fx at 60 fps for 1 s" % speed)
		assert_eq(acc.dropped_total, 0.0, "%.0fx drops nothing" % speed)


func test_player_speeds_keep_the_cap_of_eight() -> void:
	var acc: TickAccumulator = TickAccumulator.new()
	assert_eq(acc.advance(1.0, 4.0), TickAccumulator.DEFAULT_MAX_TICKS_PER_FRAME)


func _count(events: Array[SimEvent], type: StringName) -> int:
	var n: int = 0
	for e: SimEvent in events:
		if e.type == type:
			n += 1
	return n
