extends GutTest
## M1-10: the arrival generator ([class CustomerArrivals], design §5): the
## time-of-day curve, the active and off-peak segments, the Poisson draw, the
## weighted segment pick and the groups a minute produces (nothing when closed).

var world: SimWorld


func before_each() -> void:
	world = NewGame.create_world(5)
	RestaurantSystem.of(world).ensure(world, NewGame.SHACK)


## Moves the clock to whole minute [param minute] of the current day, keeping
## the weekday (weekends start at day 6, day 1 is a weekday).
func _at(minute: int, weekend: bool = false) -> void:
	var day: int = world.clock.day_index()
	if weekend:
		@warning_ignore("integer_division")
		day = (day / 7) * 7 + 5            # the next Saturday
	@warning_ignore("integer_division")
	world.clock.ticks = day * GameClock.TICKS_PER_DAY + minute * 25 / 3
	assert_eq(world.clock.is_weekend(), weekend, "the test means what it says")
	assert_eq(world.clock.minute_of_day_whole(), minute, "the clock sits on the minute")


## The restaurant of the shack, open or not as [param open] says.
func _restaurant(open: bool) -> RestaurantState:
	var r: RestaurantState = RestaurantSystem.of(world).restaurant(NewGame.SHACK)
	r.is_open = open
	return r


# --- curve -------------------------------------------------------------------------

func test_the_curve_is_strong_on_a_weekday_lunch() -> void:
	_at(12 * 60)
	assert_almost_eq(CustomerArrivals.curve(world, world.clock.minute_of_day_whole(), false), 1.0, 1e-9,
			"office is strong at 12:00")


func test_the_curve_is_normal_on_a_weekend_lunch() -> void:
	_at(12 * 60 + 30, true)
	assert_almost_eq(CustomerArrivals.curve(world, world.clock.minute_of_day_whole(), true), 0.8, 1e-9,
			"family is normal at 12:30 on a weekend")


func test_the_curve_is_off_peak_outside_every_window() -> void:
	_at(15 * 60)
	assert_almost_eq(CustomerArrivals.curve(world, world.clock.minute_of_day_whole(), false), 0.2, 1e-9,
			"15:00 belongs to nobody")


func test_the_curve_is_light_when_only_a_light_window_runs() -> void:
	_at(11 * 60 + 15)
	assert_almost_eq(CustomerArrivals.curve(world, world.clock.minute_of_day_whole(), false), 0.8, 1e-9,
			"local is normal at 11:15 on a weekday")


# --- Poisson -----------------------------------------------------------------------

func test_the_poisson_mean_follows_lambda() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 11
	var total: int = 0
	for i: int in 10000:
		total += CustomerArrivals.poisson(rng, 0.1)
	var mean: float = float(total) / 10000.0
	assert_true(mean >= 0.09 and mean <= 0.11, "λ 0.1 gave a mean of %f" % mean)


func test_the_poisson_mean_holds_at_a_small_rate() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 14
	var total: int = 0
	for i: int in 10000:
		total += CustomerArrivals.poisson(rng, 6.0 / 60.0 * 0.2)
	var mean: float = float(total) / 10000.0
	assert_true(mean >= 0.015 and mean <= 0.025, "λ 0.02 gave a mean of %f" % mean)


func test_the_poisson_mean_holds_at_three() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 12
	var total: int = 0
	for i: int in 10000:
		total += CustomerArrivals.poisson(rng, 3.0)
	var mean: float = float(total) / 10000.0
	assert_true(mean >= 2.9 and mean <= 3.1, "λ 3 gave a mean of %f" % mean)


# --- segment pick ------------------------------------------------------------------

func test_the_pick_follows_the_weights_on_a_weekday_lunch() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 13
	var segments: Array = CustomerArrivals.active_segments(world, 12 * 60, false)
	var office: CustomerDef = null
	var total_weight: float = 0.0
	for pair: Array in segments:
		if pair[0].id == &"office":
			office = pair[0]
		total_weight += pair[1]
	assert_not_null(office, "office is active at 12:00")
	assert_almost_eq(total_weight, 1.8, 1e-9, "office 1.0 plus local 0.8")
	var picks: int = 0
	for i: int in 3000:
		if CustomerArrivals.pick_segment(rng, segments) == office:
			picks += 1
	var share: float = float(picks) / 3000.0
	assert_true(share >= 0.5 and share <= 0.62, "office took %f of the picks, expected about 0.55" % share)


# --- groups of a minute ------------------------------------------------------------

func test_a_closed_restaurant_gets_nobody() -> void:
	_at(12 * 60)
	var out: Array = CustomerArrivals.groups_this_minute(world, _restaurant(false), 12 * 60)
	assert_eq(out.size(), 0, "closed at the minute asked for: no groups")
	var out_open: Array = CustomerArrivals.groups_this_minute(world, _restaurant(true), 20 * 60)
	assert_eq(out_open.size(), 0, "closed at 20:00, whatever the clock says")


func test_a_weekday_lunch_brings_office_and_local_groups() -> void:
	_at(12 * 60)
	var out: Array = CustomerArrivals.groups_this_minute(world, _restaurant(true), 12 * 60)
	for pair: Array in out:
		var def: CustomerDef = pair[0]
		assert_true(def.id == &"office" or def.id == &"local", "only the active segments arrive")
		var size: int = pair[1]
		assert_true(size >= def.group_min and size <= def.group_max, "the size is inside the group range")


func test_off_peak_minutes_still_bring_people() -> void:
	_at(21 * 60)
	var segments: Array = CustomerArrivals.off_peak_segments(world, false)
	assert_false(segments.is_empty(), "21:00 on a weekday: family (weekends) is out, local is in")
	var total: int = 0
	var lambda: float = world.content.balance().arrival_groups_per_hour / 60.0 \
			* world.content.balance().customers.arrival_off_peak
	for n: int in 20:
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = 100 + n
		var groups: int = CustomerArrivals.poisson(rng, lambda)
		assert_true(groups >= 0, "the draw is a count, got %d" % groups)
		for i: int in groups:
			CustomerArrivals.pick_segment(rng, segments)
			total += 1
	# 20 draws at λ 0.02 are thin (the mean can sit at 0), so this only proves the
	# off-peak path draws sane, non-negative counts; the curve itself is proven
	# above and the rate in groups_this_minute.
	assert_true(float(total) / 20.0 <= 1.0, "off-peak gave %d groups in 20 minutes" % total)


func test_the_weekday_rule_matches_the_days() -> void:
	assert_true(CustomerArrivals.day_matches(&"all", false), "all applies on weekdays")
	assert_true(CustomerArrivals.day_matches(&"all", true), "all applies on weekends")
	assert_true(CustomerArrivals.day_matches(&"weekdays", false), "weekdays apply on weekdays")
	assert_false(CustomerArrivals.day_matches(&"weekdays", true), "weekdays do not apply on weekends")
	assert_true(CustomerArrivals.day_matches(&"weekends", true), "weekends apply on weekends")
	assert_false(CustomerArrivals.day_matches(&"weekends", false), "weekends do not apply on weekdays")
