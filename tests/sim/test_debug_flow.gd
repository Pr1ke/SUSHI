extends GutTest
## Temporary debug 15 (M1-10): locate the failing test file by checking the
## suite one script at a time is impossible here; instead assert the clock of a
## fresh CustomerTestSupport world advances exactly 1 tick per step.


func test_debug_clock_rate() -> void:
	var w: SimWorld = CustomerTestSupport.world(5)
	var start: int = w.clock.ticks
	for i: int in 500:
		w.step()
	assert_eq(w.clock.ticks - start, 500, "500 steps advance the clock 500 ticks")
