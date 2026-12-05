extends GutTest
## GameClock maths (ticks to time, day rollover, weekday, season) and the
## ClockSystem's hour/day/season events.


func test_tick_constants_match_content() -> void:
	assert_almost_eq(GameClock.TICKS_PER_HOUR * GameClock.TICK_MINUTES, 60.0, 1e-9, "an hour is 500 ticks of 0.12 min")
	assert_eq(GameClock.TICKS_PER_DAY, GameClock.TICKS_PER_HOUR * 24)
	# One game day is 20 real minutes at 1x (CONTENT §1).
	assert_eq(GameClock.TICKS_PER_DAY, 20 * 60 * GameClock.TICKS_PER_REAL_SECOND)
	assert_eq(GameClock.DAYS_PER_YEAR, 28)


func test_new_clock_starts_on_day_one_at_six() -> void:
	var clock: GameClock = GameClock.new()
	assert_eq(clock.day(), 1)
	assert_eq(clock.hour(), 6)
	assert_eq(clock.minute(), 0)
	assert_eq(clock.weekday(), 0)
	assert_eq(clock.season_id(), &"spring")
	assert_eq(clock.year(), 1)
	assert_eq(clock.time_string(), "06:00")


func test_ticks_to_time_of_day() -> void:
	var clock: GameClock = GameClock.new(0)
	assert_eq(clock.time_string(), "00:00")
	clock.ticks = 8   # 0.96 min
	assert_eq(clock.minute(), 0)
	clock.ticks = 9   # 1.08 min
	assert_eq(clock.minute(), 1)
	clock.ticks = 499
	assert_eq(clock.time_string(), "00:59")
	clock.ticks = 500
	assert_eq(clock.time_string(), "01:00")
	assert_eq(clock.minute_of_day(), 60.0, "whole hours are exact, not 59.999")
	clock.ticks = GameClock.TICKS_PER_DAY * 3 + 6625   # 13:15 on day 4
	assert_eq(clock.day(), 4)
	assert_eq(clock.time_string(), "13:15")
	assert_almost_eq(clock.minute_of_day(), 795.0, 1e-9)
	assert_almost_eq(clock.total_minutes(), 3.0 * 1440.0 + 795.0, 1e-6)


func test_ticks_at_matches_every_minute_of_a_day() -> void:
	var mismatches: int = 0
	for h: int in 24:
		for m: int in 60:
			var t: int = GameClock.ticks_at(2, h, m)
			var at: GameClock = GameClock.new(t)
			var before: GameClock = GameClock.new(t - 1)
			var expected_before: int = (h * 60 + m - 1 + 1440) % 1440
			if at.day() != 2 or at.hour() != h or at.minute() != m \
					or before.minute_of_day_whole() != expected_before:
				mismatches += 1
	assert_eq(mismatches, 0, "ticks_at gives the first tick of each minute")


func test_day_rollover() -> void:
	var clock: GameClock = GameClock.new(GameClock.TICKS_PER_DAY - 1)
	assert_eq(clock.day(), 1)
	assert_eq(clock.time_string(), "23:59")
	clock.advance(1)
	assert_eq(clock.day(), 2)
	assert_eq(clock.time_string(), "00:00")
	assert_eq(clock.tick_of_day(), 0)
	assert_eq(clock.weekday(), 1)


func test_weekday_cycle_and_weekend() -> void:
	var weekend_days: Array[int] = []
	for day: int in range(1, 15):
		var clock: GameClock = GameClock.new(GameClock.ticks_at(day, 12, 0))
		assert_eq(clock.weekday(), (day - 1) % 7, "weekday of day %d" % day)
		if clock.is_weekend():
			weekend_days.append(day)
	assert_eq(weekend_days, [6, 7, 13, 14] as Array[int], "days 6-7 of each week are the weekend")


func test_seasons_and_years() -> void:
	var cases: Array = [
		[1, &"spring", 1, 1], [7, &"spring", 1, 7], [8, &"summer", 1, 1], [15, &"autumn", 1, 1],
		[22, &"winter", 1, 1], [28, &"winter", 1, 7], [29, &"spring", 2, 1],
	]
	for c: Array in cases:
		var day: int = c[0]
		var clock: GameClock = GameClock.new(GameClock.ticks_at(day, 0, 0))
		var season: StringName = c[1]
		var year: int = c[2]
		var day_of_season: int = c[3]
		assert_eq(clock.season_id(), season, "season of day %d" % day)
		assert_eq(clock.year(), year, "year of day %d" % day)
		assert_eq(clock.day_of_season(), day_of_season, "day of season of day %d" % day)


func test_minute_tick_conversions() -> void:
	assert_eq(GameClock.ticks_from_minutes(30.0), 250)
	assert_eq(GameClock.ticks_from_minutes(1440.0), GameClock.TICKS_PER_DAY)
	assert_eq(GameClock.minutes_from_ticks(250), 30.0)
	assert_eq(GameClock.ticks_from_minutes(GameClock.TICK_MINUTES), 1)


func test_skip_to_time_of_day_moves_forward_only() -> void:
	var clock: GameClock = GameClock.new()   # day 1, 06:00
	var skipped: int = clock.skip_to_time_of_day(17, 30)
	assert_eq(clock.day(), 1)
	assert_eq(clock.time_string(), "17:30")
	assert_eq(skipped, GameClock.ticks_at(1, 17, 30) - GameClock.ticks_at(1, 6, 0))
	clock.skip_to_time_of_day(5, 0)
	assert_eq(clock.day(), 2, "an earlier time means the next day")
	assert_eq(clock.time_string(), "05:00")


func test_clock_round_trips_through_json() -> void:
	var clock: GameClock = GameClock.new(123457)
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(clock.to_dict()))
	assert_eq(GameClock.from_dict(parsed).ticks, 123457)


func test_clock_system_advances_one_tick_per_step() -> void:
	var world: SimWorld = SimWorld.new(1)
	var start: int = world.clock.ticks
	for i: int in 37:
		world.step()
	assert_eq(world.clock.ticks, start + 37)
	assert_eq(world.tick, 37)


func test_clock_system_emits_hour_events() -> void:
	var world: SimWorld = SimWorld.new(1)   # 06:00
	var hours: Array[int] = []
	for i: int in 2 * GameClock.TICKS_PER_HOUR:
		world.step()
		for e: SimEvent in world.events.of_type(ClockSystem.EVENT_HOUR):
			hours.append(DataRead.as_int(e.data.get("hour")))
	assert_eq(hours, [7, 8] as Array[int])


func test_clock_system_emits_hour_day_season_in_order_at_season_change() -> void:
	var world: SimWorld = SimWorld.new(1)
	world.clock.ticks = GameClock.ticks_at(8, 0, 0) - 1   # last tick of day 7
	world.step()
	var types: Array[StringName] = []
	for e: SimEvent in world.events.items():
		types.append(e.type)
	assert_eq(types, [ClockSystem.EVENT_HOUR, ClockSystem.EVENT_DAY, ClockSystem.EVENT_SEASON] as Array[StringName])
	var day_event: SimEvent = world.events.of_type(ClockSystem.EVENT_DAY)[0]
	assert_eq(day_event.data, {"day": 8, "weekday": 0})
	var season_event: SimEvent = world.events.of_type(ClockSystem.EVENT_SEASON)[0]
	assert_eq(season_event.data, {"season": 1, "year": 1})


func test_clock_fast_forward_emits_every_boundary_crossed() -> void:
	var world: SimWorld = SimWorld.new(1)
	world.clock.ticks = GameClock.ticks_at(1, 23, 45)
	world.fast_forward_step(30.0)   # 23:45 -> 00:15
	assert_eq(world.clock.time_string(), "00:15")
	assert_eq(world.clock.day(), 2)
	assert_eq(world.events.of_type(ClockSystem.EVENT_HOUR).size(), 1)
	assert_eq(world.events.of_type(ClockSystem.EVENT_DAY).size(), 1)
	assert_eq(world.tick, 250, "a 30-minute step counts as 250 ticks")
