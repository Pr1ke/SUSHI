extends GutTest
## FocusPolicy (TECH §6): the state decision table, transitions, per-state frame
## caps and render switch, and the background tick budgets, which must keep
## exact game time at 4x even through a stall. Also the 60 s autosave throttle.



func test_decide_covers_every_flag_combination() -> void:
	# [focused, minimized, watch] -> state
	var table: Array[Array] = [
		[true, false, false, FocusPolicy.State.ACTIVE],
		[false, false, false, FocusPolicy.State.UNFOCUSED],
		[true, true, false, FocusPolicy.State.MINIMIZED],
		[false, true, false, FocusPolicy.State.MINIMIZED],
		[true, false, true, FocusPolicy.State.WATCH],
		[false, false, true, FocusPolicy.State.WATCH],
		[true, true, true, FocusPolicy.State.MINIMIZED],
		[false, true, true, FocusPolicy.State.MINIMIZED],
	]
	for row: Array in table:
		var focused: bool = row[0]
		var minimized: bool = row[1]
		var watch: bool = row[2]
		var expected: FocusPolicy.State = row[3]
		var got: FocusPolicy.State = FocusPolicy.decide(focused, minimized, watch)
		assert_eq(FocusPolicy.state_name(got), FocusPolicy.state_name(expected),
				"focused=%s minimized=%s watch=%s" % [focused, minimized, watch])


func test_a_typical_session_walks_through_the_states() -> void:
	# Alt-tab to a movie, minimize, restore (still unfocused), click back in.
	var steps: Array[Array] = [
		[true, false, FocusPolicy.State.ACTIVE],
		[false, false, FocusPolicy.State.UNFOCUSED],
		[false, true, FocusPolicy.State.MINIMIZED],
		[false, false, FocusPolicy.State.UNFOCUSED],
		[true, false, FocusPolicy.State.ACTIVE],
	]
	for step: Array in steps:
		var focused: bool = step[0]
		var minimized: bool = step[1]
		var expected: FocusPolicy.State = step[2]
		assert_eq(FocusPolicy.decide(focused, minimized, false), expected)


func test_default_frame_caps_follow_tech_6() -> void:
	var policy: FocusPolicy = FocusPolicy.new()
	assert_eq(policy.fps_cap(FocusPolicy.State.ACTIVE), 0, "ACTIVE is uncapped (v-sync limits it)")
	assert_eq(policy.fps_cap(FocusPolicy.State.UNFOCUSED), 20)
	assert_eq(policy.fps_cap(FocusPolicy.State.MINIMIZED), 10)
	assert_eq(policy.fps_cap(FocusPolicy.State.WATCH), 30)


func test_frame_caps_follow_settings_and_never_reach_zero_in_capped_states() -> void:
	var policy: FocusPolicy = FocusPolicy.new()
	policy.unfocused_fps = 30
	policy.active_fps = 144
	assert_eq(policy.fps_cap(FocusPolicy.State.UNFOCUSED), 30)
	assert_eq(policy.fps_cap(FocusPolicy.State.ACTIVE), 144)
	policy.unfocused_fps = 0
	policy.minimized_fps = -5
	assert_eq(policy.fps_cap(FocusPolicy.State.UNFOCUSED), 1, "0 would mean uncapped, the opposite of the setting")
	assert_eq(policy.fps_cap(FocusPolicy.State.MINIMIZED), 1)


func test_only_minimized_turns_rendering_off() -> void:
	assert_true(FocusPolicy.renders(FocusPolicy.State.ACTIVE))
	assert_true(FocusPolicy.renders(FocusPolicy.State.UNFOCUSED))
	assert_true(FocusPolicy.renders(FocusPolicy.State.WATCH))
	assert_false(FocusPolicy.renders(FocusPolicy.State.MINIMIZED))


func test_background_states() -> void:
	assert_false(FocusPolicy.is_background(FocusPolicy.State.ACTIVE))
	assert_true(FocusPolicy.is_background(FocusPolicy.State.UNFOCUSED))
	assert_true(FocusPolicy.is_background(FocusPolicy.State.MINIMIZED))
	assert_false(FocusPolicy.is_background(FocusPolicy.State.WATCH))


func test_active_keeps_the_tech_3_6_tick_budget() -> void:
	var policy: FocusPolicy = FocusPolicy.new()
	assert_eq(policy.max_ticks_per_frame(FocusPolicy.State.ACTIVE), TickAccumulator.DEFAULT_MAX_TICKS_PER_FRAME)
	assert_eq(policy.max_backlog_ticks(FocusPolicy.State.ACTIVE), float(TickAccumulator.DEFAULT_MAX_TICKS_PER_FRAME))


func test_background_tick_budget_grows_with_a_low_frame_cap() -> void:
	var policy: FocusPolicy = FocusPolicy.new()
	assert_eq(policy.max_ticks_per_frame(FocusPolicy.State.UNFOCUSED), 8, "20 fps needs 2 ticks/frame at 4x")
	policy.unfocused_fps = 5
	assert_eq(policy.max_ticks_per_frame(FocusPolicy.State.UNFOCUSED), 16, "5 fps needs 8 ticks/frame at 4x, times 2")
	assert_eq(policy.max_backlog_ticks(FocusPolicy.State.MINIMIZED), 80.0, "2 s of stall at 4x")


func test_every_capped_state_keeps_exact_time_at_4x_through_a_stall() -> void:
	var policy: FocusPolicy = FocusPolicy.new()
	for state: FocusPolicy.State in [FocusPolicy.State.UNFOCUSED, FocusPolicy.State.MINIMIZED, FocusPolicy.State.WATCH]:
		var fps: int = policy.fps_cap(state)
		var acc: TickAccumulator = TickAccumulator.new()
		acc.max_ticks_per_frame = policy.max_ticks_per_frame(state)
		acc.max_backlog_ticks = policy.max_backlog_ticks(state)
		var ticks: int = 0
		var seconds: float = 0.0
		for i: int in fps * 60:
			ticks += acc.advance(1.0 / float(fps), FocusPolicy.MAX_PLAYER_SPEED)
			seconds += 1.0 / float(fps)
		# Windows parks the process for the stall tolerance, then frames resume.
		ticks += acc.advance(policy.background_stall_sec, FocusPolicy.MAX_PLAYER_SPEED)
		seconds += policy.background_stall_sec
		for i: int in fps * 5:
			ticks += acc.advance(1.0 / float(fps), FocusPolicy.MAX_PLAYER_SPEED)
			seconds += 1.0 / float(fps)
		var expected: float = seconds * float(GameClock.TICKS_PER_REAL_SECOND) * FocusPolicy.MAX_PLAYER_SPEED
		assert_eq(acc.dropped_total, 0.0, "%s drops no time" % FocusPolicy.state_name(state))
		assert_almost_eq(float(ticks), expected, 1.0, "%s keeps exact time" % FocusPolicy.state_name(state))


func test_state_names() -> void:
	assert_eq(FocusPolicy.state_name(FocusPolicy.State.ACTIVE), "ACTIVE")
	assert_eq(FocusPolicy.state_name(FocusPolicy.State.UNFOCUSED), "UNFOCUSED")
	assert_eq(FocusPolicy.state_name(FocusPolicy.State.MINIMIZED), "MINIMIZED")
	assert_eq(FocusPolicy.state_name(FocusPolicy.State.WATCH), "WATCH")


func test_autosave_throttle_fires_at_most_once_per_minute() -> void:
	var throttle: AutosaveThrottle = AutosaveThrottle.new()
	assert_eq(throttle.seconds_until_ready(100.0), 0.0)
	assert_true(throttle.try_fire(100.0), "the first focus loss saves at once")
	assert_false(throttle.try_fire(100.5))
	assert_false(throttle.try_fire(159.9))
	assert_almost_eq(throttle.seconds_until_ready(130.0), 30.0, 0.001)
	assert_true(throttle.try_fire(160.0), "60 s later it fires again")
	assert_false(throttle.try_fire(170.0))
	throttle.reset()
	assert_true(throttle.try_fire(171.0), "reset forgets the last save")
