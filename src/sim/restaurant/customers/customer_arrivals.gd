class_name CustomerArrivals
extends RefCounted
## The arrival generator (M1-10 design §5): the time-of-day curve, the active
## segments, the Poisson draw of groups per minute, the weighted segment pick and
## the groups a whole minute produces. Pure helpers over content and the clock;
## the flow that spawns them (P04b) lives in CustomerFlow.

## Largest Poisson draw (above it the draw is clamped; design §5).
const MAX_DRAW: int = 50

## Memo of the per-minute draw setup ([method _setup]): it depends only on the
## content, the minute and weekday/weekend, and is rebuilt when another
## ContentDB asks. A pure cache: the draws themselves still run every minute.
static var _setup_content: int = 0
static var _setup_cache: Dictionary[int, Array] = {}


## The arrival curve (0..1) of game minute [param minute] on a weekday
## ([param weekend] for [member ArrivalWindow.days]): the strongest strength of
## the active windows, else [member CustomerTuning.arrival_off_peak].
static func curve(world: SimWorld, minute: int, weekend: bool) -> float:
	var tuning: CustomerTuning = world.content.balance().customers
	var best: float = tuning.arrival_off_peak
	for def: CustomerDef in world.content.all_customers():
		for window: ArrivalWindow in def.arrivals:
			if not day_matches(window.days, weekend) or not window.contains(minute):
				continue
			var strengths: Dictionary[StringName, float] = tuning.arrival_strength
			var value: float = strengths.get(window.strength, 0.0)
			best = maxf(best, value)
	return best


## The segments whose arrival windows are active at [param minute] on
## [param weekend], as [CustomerDef, weight] pairs in id order (weight = the
## strength of their strongest active window, 0..1).
static func active_segments(world: SimWorld, minute: int, weekend: bool) -> Array:
	var tuning: CustomerTuning = world.content.balance().customers
	var out: Array = []
	for def: CustomerDef in world.content.all_customers():
		var best: float = 0.0
		for window: ArrivalWindow in def.arrivals:
			if not day_matches(window.days, weekend) or not window.contains(minute):
				continue
			var strengths: Dictionary[StringName, float] = tuning.arrival_strength
			var value: float = strengths.get(window.strength, 0.0)
			best = maxf(best, value)
		if best > 0.0:
			out.append([def, best])
	return out


## The segments that are candidates off-peak: every segment with at least one
## arrival window whose [member ArrivalWindow.days] matches [param weekend], as
## [CustomerDef, 1.0] pairs in id order (design §5). Used when
## [method active_segments] is empty.
static func off_peak_segments(world: SimWorld, weekend: bool) -> Array:
	var out: Array = []
	for def: CustomerDef in world.content.all_customers():
		for window: ArrivalWindow in def.arrivals:
			if day_matches(window.days, weekend):
				out.append([def, 1.0])
				break
	return out


## A Poisson([param lambda]) draw (Knuth's product method), clamped at
## [constant MAX_DRAW]. Uses only [param rng] (design §5).
static func poisson(rng: RandomNumberGenerator, lambda: float) -> int:
	var limit: float = exp(-lambda)
	var product: float = 1.0
	var k: int = 0
	while product > limit:
		product *= rng.randf()
		k += 1
		if k >= MAX_DRAW:
			break
	return k - 1


## One segment of [param segments] (weight-ranked pairs), picked by weight,
## ties broken by id order (design §5).
static func pick_segment(rng: RandomNumberGenerator, segments: Array) -> CustomerDef:
	var total: float = 0.0
	for pair: Array in segments:
		var weight: float = pair[1]
		total += maxf(0.0, weight)
	var roll: float = rng.randf() * total
	var up_to: float = 0.0
	for pair: Array in segments:
		var pair_weight: float = pair[1]
		up_to += maxf(0.0, pair_weight)
		if roll <= up_to:
			return pair[0]
	return segments[segments.size() - 1][0]


## The groups the whole minute [param minute_of_day] produces for restaurant
## [param r], as [CustomerDef, size] pairs in segment id order: λ = base_rate
## (arrival_groups_per_hour) / 60 · curve, drawn Poisson; each group's segment
## is [method pick_segment] among [method active_segments] (or
## [method off_peak_segments] when no window is active, with λ = base_rate / 60
## · arrival_off_peak) and its size uniform in
## [member CustomerDef.group_min]..[member CustomerDef.group_max]. The caller
## names the minute and the open state comes from [param r]'s opening hours, so
## fast-forward can ask for minutes the clock has not reached yet. Empty when
## the restaurant is closed at [param minute_of_day] (design §5).
static func groups_this_minute(world: SimWorld, r: RestaurantState, minute_of_day: int) -> Array:
	if not RestaurantHours.is_open(r.opening_hours, minute_of_day):
		return []
	var weekend: bool = world.clock.is_weekend()
	var setup: Array = _setup(world, minute_of_day, weekend)
	var curve_value: float = setup[0]
	var off_peak: bool = setup[1]
	var segments: Array = setup[2]
	if segments.is_empty():
		return []
	var base_rate: float = world.content.balance().arrival_groups_per_hour
	var lambda: float = base_rate / 60.0 * (world.content.balance().customers.arrival_off_peak
			if off_peak else curve_value) * r.arrival_scale
	var rng: RandomNumberGenerator = world.rng(&"customers")
	var out: Array = []
	var groups: int = poisson(rng, lambda)
	for i: int in groups:
		var def: CustomerDef = pick_segment(rng, segments)
		var span: int = def.group_max - def.group_min
		var size: int = def.group_min
		if span > 0:
			size += rng.randi_range(0, span)
		out.append([def, size])
	return out


## True when window [param days] applies on a [param weekend] day: [code]all[/code]
## always, [code]weekdays[/code] only on weekdays, [code]weekends[/code] only on
## weekends (design §5).
static func day_matches(days: StringName, weekend: bool) -> bool:
	match days:
		&"all":
			return true
		&"weekdays":
			return not weekend
		&"weekends":
			return weekend
	return false


# The draw setup of [param minute] on [param weekend]: [curve value, off peak,
# segments] ([method curve], then [method active_segments], else
# [method off_peak_segments]), memoised per ContentDB.
static func _setup(world: SimWorld, minute: int, weekend: bool) -> Array:
	var content_id: int = world.content.get_instance_id()
	if content_id != _setup_content:
		_setup_content = content_id
		_setup_cache.clear()
	var key: int = minute * 2 + (1 if weekend else 0)
	if not _setup_cache.has(key):
		var segments: Array = active_segments(world, minute, weekend)
		var off_peak: bool = segments.is_empty()
		if off_peak:
			segments = off_peak_segments(world, weekend)
		_setup_cache[key] = [curve(world, minute, weekend), off_peak, segments]
	return _setup_cache[key]
