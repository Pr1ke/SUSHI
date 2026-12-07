extends GutTest
## M1-01 acceptance: stress, health and the bounded losses (GDD §8.2, R2): fish
## die only after health has stayed under 20 % for more than 2 game hours, and
## never faster than 5 % of the cohort per game hour.

const MAP: StringName = LivestockTestSupport.MAP

var world: SimWorld
var ls: LivestockSystem
var tank: TankState


func before_each() -> void:
	world = LivestockTestSupport.world_with_tank()
	ls = LivestockSystem.of(world)
	tank = LivestockTestSupport.stock_salmon(world, LivestockTestSupport.TANK_A)


## Runs [param minutes] with [param pin] called before every tick and returns
## the deaths as [minute, count] pairs (minutes from the start of the run).
func _run_collecting_deaths(minutes: float, pin: Callable) -> Array[Vector2]:
	var deaths: Array[Vector2] = []
	var n: int = GameClock.ticks_from_minutes(minutes)
	for i: int in n:
		pin.call()
		if tank.feed < 5.0:
			ls.add_feed(world, tank.id, 100.0)
		world.step()
		for e: SimEvent in world.events.of_type(LivestockSystem.EVENT_FISH_LOST):
			deaths.append(Vector2((i + 1) * GameClock.TICK_MINUTES, DataRead.as_float(e.data.get("count"))))
	return deaths


func _total(deaths: Array[Vector2]) -> int:
	var n: int = 0
	for d: Vector2 in deaths:
		n += int(d.y)
	return n


## The most fish lost in any 60-minute window.
func _worst_hour(deaths: Array[Vector2]) -> int:
	var worst: int = 0
	for a: Vector2 in deaths:
		var n: int = 0
		for b: Vector2 in deaths:
			if b.x >= a.x and b.x < a.x + 60.0:
				n += int(b.y)
		worst = maxi(worst, n)
	return worst


func test_no_losses_before_the_2_hour_low_health_window() -> void:
	var deaths: Array[Vector2] = _run_collecting_deaths(12.0 * 60.0, func() -> void:
		tank.cohort.health = 0.0
		tank.cohort.stress = 1.0)
	assert_gt(deaths.size(), 0, "fish do die at health 0 eventually")
	assert_gt(deaths[0].x, 120.0, "the first loss comes after more than 2 h under 20 % health")


func test_losses_never_exceed_5_percent_per_game_hour() -> void:
	var deaths: Array[Vector2] = _run_collecting_deaths(20.0 * 60.0, func() -> void:
		tank.cohort.health = 0.0
		tank.cohort.stress = 1.0)
	assert_lte(_worst_hour(deaths), 1, "20 fish: at most 1 (5 %) in any game hour")
	assert_lte(_total(deaths), floori(0.05 * 20.0 * 18.0), "at most 5 %/h over the 18 h after the window")
	assert_gte(_total(deaths), 10, "the cap is reached at health 0, not undershot")
	assert_eq(tank.fish_count(), 20 - _total(deaths), "the fish_lost events add up")
	assert_eq(ls.fish_lost_total, _total(deaths))


func test_a_short_dip_under_20_percent_loses_nothing() -> void:
	tank.cohort.health = 0.15
	var deaths: Array[Vector2] = _run_collecting_deaths(6.0 * 60.0, func() -> void: pass)
	assert_eq(deaths.size(), 0, "health recovers above 20 % within 2 h at good conditions")
	assert_gt(tank.cohort.health, 0.2)
	assert_eq(tank.cohort.low_health_min, 0.0, "the window reset")


func test_bad_water_builds_stress_then_lowers_health_then_bounded_losses() -> void:
	var warnings: Array[SimEvent] = []
	var deaths: Array[Vector2] = []
	var minutes: float = 0.0
	var first_low: float = -1.0
	for i: int in GameClock.ticks_from_minutes(30.0 * 60.0):
		tank.water.oxygen = 0.0
		if tank.feed < 5.0:
			ls.add_feed(world, tank.id, 100.0)
		world.step()
		minutes += GameClock.TICK_MINUTES
		warnings.append_array(world.events.of_type(LivestockSystem.EVENT_STRESS_WARNING))
		for e: SimEvent in world.events.of_type(LivestockSystem.EVENT_FISH_LOST):
			deaths.append(Vector2(minutes, DataRead.as_float(e.data.get("count"))))
		if first_low < 0.0 and tank.is_stocked() and tank.cohort.health < 0.2:
			first_low = minutes
	assert_eq(warnings.size(), 1, "one early stress warning, not one per tick")
	assert_eq(DataRead.as_string(warnings[0].data.get("cause")), "oxygen", "the warning names the unmet need")
	assert_lt(warnings[0].tick, world.tick - GameClock.ticks_from_minutes(20.0 * 60.0), "it fired early")
	assert_gt(first_low, 0.0, "health fell under 20 %")
	assert_gt(deaths.size(), 0)
	assert_gt(deaths[0].x - first_low, 120.0, "losses only after the 2 h window")
	assert_lte(_worst_hour(deaths), 1, "never more than 5 % per hour")


func test_stress_recovers_when_needs_are_met_again() -> void:
	tank.cohort.stress = 0.6
	tank.cohort.stress_warned = true
	LivestockTestSupport.run_minutes(world, 10.0 * 60.0, func() -> void:
		if tank.feed < 5.0:
			ls.add_feed(world, tank.id, 100.0))
	assert_eq(tank.cohort.stress, 0.0)
	assert_false(tank.cohort.stress_warned, "re-armed for the next problem")
	assert_gt(tank.cohort.health, 0.99, "health back up")


func test_sickness_needs_low_health_and_pathogens_and_ends_with_clean_water() -> void:
	tank.cohort.health = 0.3
	tank.cohort.stress = 0.8
	var sick_events: int = 0
	for i: int in GameClock.ticks_from_minutes(72.0 * 60.0):
		tank.water.pathogens = 0.9
		tank.cohort.stress = 0.8
		tank.cohort.health = maxf(tank.cohort.health, 0.3)
		world.step()
		sick_events += world.events.of_type(LivestockSystem.EVENT_SICK).size()
		if tank.cohort.sick:
			break
	assert_true(tank.cohort.sick, "10 %/h for up to 72 h: sick (seeded, deterministic)")
	assert_eq(sick_events, 1)
	tank.water.pathogens = 0.0
	world.step()
	assert_false(tank.cohort.sick, "clean water ends the sickness")


func test_healthy_fish_never_get_sick() -> void:
	for i: int in GameClock.ticks_from_minutes(48.0 * 60.0):
		tank.water.pathogens = 0.9
		if tank.feed < 5.0:
			ls.add_feed(world, tank.id, 100.0)
		world.step()
	assert_false(tank.cohort.sick, "health stays above the sickness threshold")


func test_an_unconnected_tank_drifts_toward_bad_water() -> void:
	world = LivestockTestSupport.two_tank_world()
	ls = LivestockSystem.of(world)
	var good: TankState = LivestockTestSupport.stock_salmon(world, LivestockTestSupport.TANK_A)
	var bad: TankState = LivestockTestSupport.stock_salmon(world, LivestockTestSupport.TANK_B)
	assert_true(good.connected)
	assert_false(bad.connected, "nothing reaches tank B")
	LivestockTestSupport.run_minutes(world, 18.0 * 60.0)
	var t: LivestockTuning = world.content.balance().livestock
	assert_gt(bad.water.nutrients, 60.0, "waste builds up without flow")
	assert_gt(bad.water.temp_c, good.water.temp_c, "still water warms toward the air")
	assert_lt(bad.water.clarity, good.water.clarity)
	assert_gt(bad.water.pathogens, good.water.pathogens)
	assert_lt(good.water.nutrients, 40.0, "flow keeps the connected tank clean")
	assert_gt(bad.cohort.stress, 0.0, "the unconnected tank's fish are stressed")
	assert_eq(good.cohort.stress, 0.0)
	assert_lt(bad.cohort.progress, good.cohort.progress, "and grow slower")
	assert_almost_eq(good.water.temp_c, (0.3 * t.sea_temp_c + 0.06 * t.ambient_temp_c) / 0.36, 0.3,
			"the connected tank settles between sea and air temperature")


func test_a_water_change_cleans_half_the_water() -> void:
	tank.water.nutrients = 80.0
	tank.water.pathogens = 0.5
	tank.water.oxygen = 3.0
	assert_eq(GridTestSupport.run(world, WaterChangeCommand.new(MAP, tank.id)), "")
	assert_almost_eq(tank.water.nutrients, 40.0, 0.5, "half the water replaced")
	assert_almost_eq(tank.water.pathogens, 0.25, 0.01)
	assert_almost_eq(tank.water.oxygen, 6.0, 0.1)
