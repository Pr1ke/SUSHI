extends GutTest
## M1-10 acceptance (design §10): the shack on a weekday with the stub pass at
## 5 minutes, from 11:00 to 15:30, for three seeds. Checks the lunch arrivals,
## that everybody has an outcome by 15:30, the watchdog bound, and the same seed
## twice giving equal stats.

const SHACK: StringName = NewGame.SHACK
## The seeds the packet lists; the lunch window is 8..16 groups for all of them.
const SEEDS: Array[int] = [5, 7, 11]
## Outcome counters a group can end in (design §10).
const OUTCOME_FIELDS: Array[StringName] = [&"ate", &"left_patience", &"walked_out", &"no_dish",
		&"closed_out", &"turned_away", &"stuck"]


## Runs one world from 11:00 to [param end_minute] (minutes since midnight) and
## returns the restaurant state. [param trace] accumulates the lunch-window
## arrivals (counted from the arrival events) and the largest group age seen.
func _run(world_seed: int, end_minute: int, trace: Dictionary) -> RestaurantState:
	var world: SimWorld = CustomerTestSupport.world(world_seed)
	assert_false(world.clock.is_weekend(), "day 1 is a weekday")
	CustomerTestSupport.run_to(world, 11, 0)
	DebugStubPassCommand.new(SHACK, 5.0).apply(world)
	var r: RestaurantState = CustomerTestSupport.restaurant(world)
	var lunch_start: int = 11 * 60 + 30
	var lunch_end: int = 13 * 60 + 30
	var end_ticks: int = GameClock.ticks_from_minutes(end_minute) - GameClock.ticks_from_minutes(11 * 60)
	for i: int in end_ticks:
		world.step()
		var minute: int = world.clock.minute_of_day_whole()
		if minute >= lunch_start and minute < lunch_end:
			trace["arrivals"] = DataRead.as_int(trace.get("arrivals")) + world.events.of_type(CustomerFlow.EVENT_ARRIVED).size()
		if i % 50 == 0:
			for g: CustomerGroup in r.groups:
				trace["max_age"] = maxf(DataRead.as_float(trace.get("max_age")), g.age_min)
	return r


## The arrivals between 11:30 and 13:30 are 8..16 groups for every seed.
func test_lunch_arrivals_in_the_band() -> void:
	for world_seed: int in SEEDS:
		var trace: Dictionary = {}
		_run(world_seed, 15 * 60 + 30, trace)
		var arrivals: int = DataRead.as_int(trace.get("arrivals"))
		assert_between(arrivals, 8, 16, "seed %d: lunch arrivals" % world_seed)


## At 15:30 nobody is left and the counters add up, stuck == 0.
func test_everybody_left_and_the_counters_add_up() -> void:
	for world_seed: int in SEEDS:
		var trace: Dictionary = {}
		var r: RestaurantState = _run(world_seed, 15 * 60 + 30, trace)
		assert_eq(r.groups.size(), 0, "seed %d: nobody is left at 15:30" % world_seed)
		var outcomes: int = 0
		for field: StringName in OUTCOME_FIELDS:
			outcomes += DataRead.as_int(r.stats.to_dict().get(field))
		assert_eq(outcomes, DataRead.as_int(r.stats.to_dict().get(&"arrived")), "seed %d: the counters add up" % world_seed)
		assert_eq(DataRead.as_int(r.stats.to_dict().get(&"stuck")), 0, "seed %d: nothing got stuck" % world_seed)


## The watchdog bound: no group's age_min ever exceeds 120 (sampled every 50 ticks).
func test_watchdog_bound() -> void:
	for world_seed: int in SEEDS:
		var trace: Dictionary = {}
		_run(world_seed, 15 * 60 + 30, trace)
		assert_lte(DataRead.as_float(trace.get("max_age")), 120.0, "seed %d: watchdog bound" % world_seed)


## The same seed twice gives equal stats (determinism, design §10).
func test_same_seed_twice() -> void:
	for world_seed: int in SEEDS:
		var a: RestaurantState = _run(world_seed, 15 * 60 + 30, {})
		var b: RestaurantState = _run(world_seed, 15 * 60 + 30, {})
		assert_eq(a.stats.to_dict(), b.stats.to_dict(), "seed %d: same stats" % world_seed)
