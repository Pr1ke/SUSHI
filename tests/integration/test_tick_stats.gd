extends GutTest
## M0-11: TickStats (ring buffer, average, nearest-rank percentile) and the F3
## overlay text built from it.


func test_average_percentile_and_max() -> void:
	var stats: TickStats = TickStats.new(100)
	for i: int in range(1, 101):
		stats.add_ms(float(i))
	assert_eq(stats.count(), 100)
	assert_almost_eq(stats.average_ms(), 50.5, 0.0001)
	assert_eq(stats.percentile_ms(99.0), 99.0)
	assert_eq(stats.percentile_ms(50.0), 50.0)
	assert_eq(stats.percentile_ms(100.0), 100.0)
	assert_eq(stats.percentile_ms(0.0), 1.0)
	assert_eq(stats.max_ms(), 100.0)


func test_ring_buffer_keeps_the_newest_samples_in_order() -> void:
	var stats: TickStats = TickStats.new(3)
	for v: float in [1.0, 2.0, 3.0, 4.0, 5.0]:
		stats.add_ms(v)
	assert_eq(stats.count(), 3)
	assert_eq(stats.total_count, 5)
	assert_eq(stats.samples(), PackedFloat64Array([3.0, 4.0, 5.0]))
	stats.add_usec(6000)
	assert_eq(stats.samples(), PackedFloat64Array([4.0, 5.0, 6.0]))
	stats.clear()
	assert_eq(stats.count(), 0)
	assert_eq(stats.average_ms(), 0.0)
	assert_eq(stats.percentile_ms(99.0), 0.0)


func test_overlay_text_has_every_tech_10_field() -> void:
	var world: SimWorld = NewGame.create_world(3)
	var stats: TickStats = TickStats.new()
	stats.add_ms(0.5)
	stats.add_ms(1.5)
	var text: String = "\n".join(DebugOverlay.compose(world, 60.0, stats, 2.0, 0.0, 4.0, false, "ACTIVE"))
	for part: String in ["fps 60", "tick 1.000 ms avg", "1.500 p99", "behind 2.0 ticks", "speed 4x",
			"focus ACTIVE", "day 1 06:00", "entities %d" % world.entities.count()]:
		assert_string_contains(text, part)
	var kinds: Array[StringName] = world.entities.kinds()
	for i: int in mini(kinds.size(), DebugOverlay.MAX_KINDS):
		assert_string_contains(text, String(kinds[i]))
	if kinds.size() > DebugOverlay.MAX_KINDS:
		assert_string_contains(text, "(%d more kinds)" % (kinds.size() - DebugOverlay.MAX_KINDS), "the rest summed up (M1-09: 2 maps)")
	var paused: String = "\n".join(DebugOverlay.compose(null, 0.0, stats, 0.0, 3.0, 1.0, true, "MINIMIZED"))
	assert_string_contains(paused, "PAUSED")
	assert_string_contains(paused, "no world")
