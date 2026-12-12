class_name CustomerArrivals
extends RefCounted
## The arrival generator (M1-10 design §5): the time-of-day curve, the active
## segments, the Poisson draw of groups per minute, the weighted segment pick and
## the groups a whole minute produces. Pure helpers over content and the clock;
## the flow that spawns them (P04b) lives in CustomerFlow.

## Largest Poisson draw (above it the draw is clamped; design §5).
const MAX_DRAW: int = 50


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
            best = maxf(best, tuning.arrival_strength.get(window.strength, 0.0))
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
            best = maxf(best, tuning.arrival_strength.get(window.strength, 0.0))
        if best > 0.0:
            out.append([def, best])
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
        total += maxf(0.0, pair[1])
    var roll: float = rng.randf() * total
    var up_to: float = 0.0
    for pair: Array in segments:
        up_to += maxf(0.0, pair[1])
        if roll <= up_to:
            return pair[0]
    return segments[segments.size() - 1][0]


## The groups the minute [param minute] produces for restaurant [param r]:
## [CustomerDef, size] pairs in segment id order. Empty when the restaurant is
## closed. λ = arrival_groups_per_hour / 60 · curve · strength of the segment's
## strongest active window (design §5); each group's size is uniform in
## [member CustomerDef.group_min]..[member CustomerDef.group_max].
static func groups_this_minute(world: SimWorld, r: RestaurantState) -> Array:
    if not r.is_open:
        return []
    var tuning: CustomerTuning = world.content.balance().customers
    var weekend: bool = world.clock.is_weekend()
    var minute: int = world.clock.minute_of_day_whole()
    var curve_value: float = curve(world, minute, weekend)
    var rng: RandomNumberGenerator = world.rng(&"customers")
    var out: Array = []
    for pair: Array in active_segments(world, minute, weekend):
        var def: CustomerDef = pair[0]
        var weight: float = pair[1]
        var lambda: float = tuning.arrival_groups_per_hour / 60.0 * curve_value * weight
        var groups: int = poisson(rng, lambda)
        for i: int in groups:
            var span: int = def.group_max - def.group_min
            var size: int = def.group_min
            if span > 0:
                size += rng.randi_range(0, span)
            out.append([def, size])
    return out


## The groups one whole minute produces, as [CustomerDef, size] pairs in segment
## id order: λ = base_rate (arrival_groups_per_hour) / 60 · curve, drawn Poisson;
## each group's segment is [method pick_segment] among [method active_segments]
## and its size uniform in [member CustomerDef.group_min]..[member CustomerDef.group_max].
## Empty when the restaurant is closed (design §5).
static func groups_this_minute(world: SimWorld, r: RestaurantState) -> Array:
    if not r.is_open:
        return []
    var weekend: bool = world.clock.is_weekend()
    var minute: int = world.clock.minute_of_day_whole()
    var curve_value: float = curve(world, minute, weekend)
    var segments: Array = active_segments(world, minute, weekend)
    if segments.is_empty():
        return []
    var base_rate: float = world.content.balance().restaurant.arrival_groups_per_hour
    var rng: RandomNumberGenerator = world.rng(&"customers")
    var out: Array = []
    var groups: int = poisson(rng, base_rate / 60.0 * curve_value)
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
