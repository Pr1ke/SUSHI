extends GutTest
## M1-01 acceptance: growth at ideal conditions, the temperature slowdown of
## CONTENT §2, and the need factors. Worlds: [LivestockTestSupport].

const MAP: StringName = LivestockTestSupport.MAP
const DAY_MIN: float = 1440.0

var world: SimWorld
var ls: LivestockSystem
var tank: TankState
var salmon: SpeciesDef


func before_each() -> void:
	world = LivestockTestSupport.world_with_tank()
	ls = LivestockSystem.of(world)
	tank = LivestockTestSupport.stock_salmon(world, LivestockTestSupport.TANK_A)
	salmon = world.content.species(&"salmon")


## Keeps the hopper full, as a diligent player would.
func _refill() -> void:
	if tank.feed < 5.0:
		ls.add_feed(world, tank.id, 100.0)


func test_the_tank_is_connected_and_starts_ideal() -> void:
	assert_true(tank.connected, "the sea intake touches tank A")
	assert_eq(tank.cohort.count, 20)
	assert_almost_eq(tank.feed, 40.0, 0.01, "the hopper was filled (one tick eaten since)")
	var report: Dictionary = ls.condition_report(world, tank.id)
	var condition: float = DataRead.as_float(report.get("condition"))
	assert_eq(condition, 1.0, "every need met at the start: %s" % report)


func test_salmon_reach_market_size_in_3_days_at_ideal_conditions() -> void:
	var lowest: Array[float] = [1.0]
	var watch: Callable = func() -> void:
		_refill()
		var c: float = DataRead.as_float(ls.condition_report(world, tank.id).get("condition"))
		lowest[0] = minf(lowest[0], c)
	# Up to 2 % before day 3 the median fish isn't there yet...
	LivestockTestSupport.run_minutes(world, 3.0 * DAY_MIN * 0.98 - world.tick * GameClock.TICK_MINUTES, watch)
	assert_lt(tank.cohort.progress, 1.0, "not at market size before 2.94 days")
	assert_lt(tank.cohort.avg_weight_kg(salmon), salmon.market_weight_kg * 0.98)
	# ...and by 2 % after it, it is.
	LivestockTestSupport.run_minutes(world, 3.0 * DAY_MIN * 0.04, watch)
	assert_gte(tank.cohort.progress, 1.0, "at market size by 3.06 days")
	assert_almost_eq(tank.cohort.avg_weight_kg(salmon), salmon.market_weight_kg, salmon.market_weight_kg * 0.02,
			"average weight within 2 % of market size")
	assert_eq(lowest[0], 1.0, "conditions stayed ideal the whole time (full tank, connected, fed)")
	assert_eq(tank.cohort.count, 20, "no fish lost")
	assert_eq(tank.cohort.health, 1.0)
	assert_eq(tank.cohort.stress, 0.0)
	assert_gte(tank.water.oxygen, salmon.min_oxygen, "a full tank of market-size salmon still has oxygen")
	assert_lt(tank.water.nutrients, salmon.max_nutrients)


func test_progress_is_exactly_proportional_to_time_at_ideal_conditions() -> void:
	LivestockTestSupport.run_minutes(world, DAY_MIN, _refill)
	assert_almost_eq(tank.cohort.progress, (DAY_MIN + GameClock.TICK_MINUTES) / (3.0 * DAY_MIN), 0.000001,
			"one third of the way after a day (plus the fed setup tick; the stocking tick had no feed yet)")


func test_growth_stops_at_market_size() -> void:
	LivestockTestSupport.run_minutes(world, 4.0 * DAY_MIN, _refill)
	assert_almost_eq(tank.cohort.progress, tank.cohort.max_progress(), 0.000001)
	assert_eq(tank.cohort.avg_weight_kg(salmon), salmon.market_weight_kg, "every fish is at market size")
	assert_eq(tank.cohort.count_at_or_above(salmon, salmon.market_weight_kg), 20)


# --- CONTENT §2 temperature tolerance ------------------------------------------------

func _growth_in_one_day_at(temp_c: float) -> float:
	var start: float = tank.cohort.progress
	LivestockTestSupport.run_minutes(world, DAY_MIN, func() -> void:
		_refill()
		tank.water.temp_c = temp_c)
	return tank.cohort.progress - start


func test_out_of_range_temperature_slows_growth_as_content_specifies() -> void:
	var ideal: float = 1.0 / 3.0
	assert_almost_eq(_growth_in_one_day_at(16.5), ideal * 0.7, 0.0005, "2.5 C above the range: 70 %")


func test_temperature_5c_out_of_range_grows_at_40_percent() -> void:
	assert_almost_eq(_growth_in_one_day_at(3.0), (1.0 / 3.0) * 0.4, 0.0005, "5 C below the range: 40 %")


func test_temperature_beyond_5c_stops_growth() -> void:
	assert_eq(_growth_in_one_day_at(19.5), 0.0, "5.5 C above the range: no growth")


func test_temperature_factor_follows_content_2() -> void:
	var b: BalanceDef = world.content.balance()
	assert_eq(LivestockModel.temperature_factor(salmon, 8.0, b), 1.0, "range edge")
	assert_eq(LivestockModel.temperature_factor(salmon, 14.0, b), 1.0, "range edge")
	assert_almost_eq(LivestockModel.temperature_factor(salmon, 15.0, b), 0.88, 0.000001, "1 C out")
	assert_almost_eq(LivestockModel.temperature_factor(salmon, 5.5, b), 0.7, 0.000001, "2.5 C below")
	assert_almost_eq(LivestockModel.temperature_factor(salmon, 19.0, b), 0.4, 0.000001, "5 C out")
	assert_eq(LivestockModel.temperature_factor(salmon, 19.1, b), 0.0, "beyond 5 C")
	assert_eq(LivestockModel.temperature_factor(salmon, 2.0, b), 0.0, "6 C below")


func test_other_need_factors() -> void:
	var t: LivestockTuning = world.content.balance().livestock
	assert_eq(LivestockModel.oxygen_factor(salmon, 7.0, t), 1.0, "salmon need >= 7 mg/L")
	assert_almost_eq(LivestockModel.oxygen_factor(salmon, 5.5, t), 0.5, 0.000001)
	assert_eq(LivestockModel.oxygen_factor(salmon, 4.0, t), 0.0)
	assert_eq(LivestockModel.nutrient_factor(salmon, 60.0, t), 1.0, "nutrients up to 60 are fine")
	assert_almost_eq(LivestockModel.nutrient_factor(salmon, 75.0, t), 0.5, 0.000001)
	assert_eq(LivestockModel.nutrient_factor(salmon, 95.0, t), 0.0)
	assert_eq(LivestockModel.clarity_factor(0.4, t), 1.0)
	assert_almost_eq(LivestockModel.clarity_factor(0.0, t), 0.5, 0.000001)
	var w: TankWater = TankWater.clean_sea(t)
	w.salinity = &"fresh"
	var factors: PackedFloat32Array = LivestockModel.need_factors(salmon, w, world.content.balance())
	assert_eq(factors[4], 0.0, "salmon can't live in fresh water")
	assert_eq(LivestockModel.NEEDS[LivestockModel.limiting_need(factors)], &"salinity")


func test_hunger_stops_growth_and_stresses_after_a_day() -> void:
	tank.feed = 0.0
	var start: float = tank.cohort.progress
	LivestockTestSupport.run_minutes(world, DAY_MIN - 1.0)
	assert_eq(tank.cohort.progress, start, "no feed, no growth")
	assert_eq(tank.cohort.stress, 0.0, "no hunger stress within the first day")
	LivestockTestSupport.run_minutes(world, 120.0)
	assert_gt(tank.cohort.stress, 0.0, "hunger stress after a day without feed")


func test_feed_is_eaten_at_the_species_rate() -> void:
	LivestockTestSupport.run_minutes(world, 12.0 * 60.0)
	assert_almost_eq(tank.feed, 40.0 - 20.0 * (720.0 + GameClock.TICK_MINUTES) / DAY_MIN, 0.0001,
			"20 salmon eat 1 pellet each per day: 10 in 12 hours (plus the tick after feeding)")
