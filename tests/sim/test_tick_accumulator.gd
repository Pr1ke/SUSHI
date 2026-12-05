extends GutTest
## TickAccumulator: real time to ticks, speeds, alpha, the per-frame cap and
## sim_behind handling.


func _run(acc: TickAccumulator, frames: int, delta: float, speed: float) -> int:
	var total: int = 0
	for i: int in frames:
		total += acc.advance(delta, speed)
	return total


func test_one_second_at_1x_is_ten_ticks() -> void:
	var acc: TickAccumulator = TickAccumulator.new()
	assert_eq(_run(acc, 10, 0.1, 1.0), 10)
	assert_false(acc.sim_behind)


func test_speeds_scale_tick_count_over_60_seconds() -> void:
	for speed: float in [1.0, 2.0, 4.0]:
		var acc: TickAccumulator = TickAccumulator.new()
		var ticks: int = _run(acc, 3600, 1.0 / 60.0, speed)
		var expected: float = 600.0 * speed
		assert_almost_eq(float(ticks), expected, 1.0, "%.0fx at 60 fps for 60 s" % speed)
		assert_eq(acc.dropped_total, 0.0)


func test_low_frame_rates_still_keep_time() -> void:
	# 20 fps (the unfocused cap) at 4x: 2 ticks per frame, nothing dropped.
	var acc: TickAccumulator = TickAccumulator.new()
	assert_almost_eq(float(_run(acc, 1200, 1.0 / 20.0, 4.0)), 2400.0, 1.0)
	assert_eq(acc.dropped_total, 0.0)


func test_pause_runs_nothing_and_freezes_alpha() -> void:
	var acc: TickAccumulator = TickAccumulator.new()
	acc.advance(0.05, 1.0)
	var alpha: float = acc.alpha()
	assert_almost_eq(alpha, 0.5, 1e-9)
	assert_eq(_run(acc, 100, 0.1, 0.0), 0)
	assert_eq(acc.alpha(), alpha)


func test_alpha_is_the_fraction_of_the_next_tick() -> void:
	var acc: TickAccumulator = TickAccumulator.new()
	assert_eq(acc.advance(0.025, 1.0), 0)
	assert_almost_eq(acc.alpha(), 0.25, 1e-9)
	assert_eq(acc.advance(0.1, 1.0), 1)
	assert_almost_eq(acc.alpha(), 0.25, 1e-9)
	for i: int in 200:
		acc.advance(0.0137, 4.0)
		assert_between(acc.alpha(), 0.0, 1.0)


func test_cap_and_sim_behind_never_spiral() -> void:
	var acc: TickAccumulator = TickAccumulator.new()
	# A 1 s frame at 4x owes 40 ticks: run 8, keep up to 8 as backlog, drop the rest.
	assert_eq(acc.advance(1.0, 4.0), TickAccumulator.DEFAULT_MAX_TICKS_PER_FRAME)
	assert_true(acc.sim_behind)
	assert_almost_eq(acc.dropped_last, 40.0 - 8.0 - 9.0, 1e-9)
	assert_eq(acc.alpha(), 1.0, "a backlog shows the newest state")
	# Sustained overload: always exactly the cap, the backlog stays bounded.
	for i: int in 100:
		assert_eq(acc.advance(1.0, 4.0), 8)
		assert_lt(acc.backlog(), acc.max_backlog_ticks + 0.001)
	# Load goes away: the backlog drains, then sim_behind clears.
	var frames: int = 0
	while acc.backlog() > 0.0 and frames < 10:
		acc.advance(1.0 / 60.0, 1.0)
		frames += 1
	assert_lt(frames, 3, "backlog drains within a couple of frames")
	assert_false(acc.sim_behind)


func test_single_hitch_is_caught_up_without_dropping() -> void:
	var acc: TickAccumulator = TickAccumulator.new()
	_run(acc, 60, 1.0 / 60.0, 4.0)
	var before: int = acc.ticks_total
	# A 0.3 s hitch at 4x owes 12 ticks: 8 now, 4 on the next frames.
	assert_eq(acc.advance(0.3, 4.0), 8)
	assert_false(acc.sim_behind)
	_run(acc, 60, 1.0 / 60.0, 4.0)
	assert_almost_eq(float(acc.ticks_total - before), 12.0 + 40.0, 1.0)
	assert_eq(acc.dropped_total, 0.0)


func test_cap_is_adjustable() -> void:
	var acc: TickAccumulator = TickAccumulator.new()
	acc.max_ticks_per_frame = 32
	assert_eq(acc.advance(1.0, 4.0), 32)


func test_reset_forgets_owed_time() -> void:
	var acc: TickAccumulator = TickAccumulator.new()
	acc.advance(1.0, 4.0)
	acc.reset()
	assert_eq(acc.alpha(), 0.0)
	assert_eq(acc.ticks_total, 0)
	assert_false(acc.sim_behind)
	assert_eq(acc.advance(0.05, 1.0), 0)
