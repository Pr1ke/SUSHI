class_name CustomerSatisfaction
extends RefCounted
## Satisfaction and reviews (M1-10 design §7): six components (wait, quality,
## freshness, price, variety, seat) weighted into a 0..100 score, stars, and the
## review a group posts when it leaves. Called by [class CustomerFlow] when a
## group starts LEAVING; M3-07 adds rating and reputation on top of the records.

## The satisfaction components with a weight in [member CustomerTuning.satisfaction_weights].
const COMPONENTS: Array[StringName] = [&"wait", &"quality", &"freshness", &"price", &"variety", &"seat"]

## Reasons a group that leaves still gets a score (walkouts, no-dish and stuck
## are capped at [constant CAP_SCORE]).
const SCORED_REASONS: Array[StringName] = [&"done", &"walkout", &"no_dish", &"stuck"]
## The score cap of walkouts, no-dish leavers and stuck groups.
const CAP_SCORE: float = 20.0


## The six components of [param group]'s visit, each 0..1 (design §7): the wait
## over patience, the mean quality and freshness of the served members, the price
## against the budget, the menu variety, and the seat kind against the segment's
## preference.
static func components(world: SimWorld, r: RestaurantState, group: CustomerGroup) -> Dictionary:
	var segment: CustomerDef = world.content.customer(group.segment)
	var out: Dictionary = {}
	out[&"wait"] = wait_component(world, group, segment)
	out[&"quality"] = quality_component(group)
	out[&"freshness"] = freshness_component(group)
	out[&"price"] = price_component(world, r, group, segment)
	out[&"variety"] = variety_component(world, r)
	out[&"seat"] = seat_component(world, r, group, segment)
	return out


## The score 0..100 (design §7): 100 × Σ weight × component, minus the sold-out
## penalty, clamped; walkouts, no-dish leavers and stuck groups are capped at
## [constant CAP_SCORE]. Queue leavers (patience, closed, full) get no score.
static func score(world: SimWorld, r: RestaurantState, group: CustomerGroup) -> float:
	if not SCORED_REASONS.has(group.leave_reason):
		return 0.0
	var tuning: CustomerTuning = world.content.balance().customers
	var parts: Dictionary = components(world, r, group)
	var total: float = 0.0
	for key: StringName in COMPONENTS:
		var weight: float = tuning.satisfaction_weights.get(key, 0.0)
		var part: float = parts.get(key, 0.0)
		total += weight * part
	var sold_out_members: int = 0
	for member: Customer in group.members:
		if member.first_pick_sold_out:
			sold_out_members += 1
	var value: float = 100.0 * total - tuning.sold_out_penalty * float(sold_out_members)
	value = clampf(value, 0.0, 100.0)
	if group.leave_reason == &"walkout" or group.leave_reason == &"no_dish" or group.leave_reason == &"stuck":
		value = minf(value, CAP_SCORE)
	return value


## Stars 1..5 of [param score_value] (design §7): clamp(1 + floor(score / 20), 1, 5).
static func stars(score_value: float) -> int:
	var step: int = floori(score_value / 20.0)
	return clampi(1 + step, 1, 5)


## Posts the group's review when it qualifies (design §7): walkouts always, a
## group that ate with [member CustomerTuning.review_chance] chance. Keeps the
## newest [member CustomerTuning.reviews_kept] and pushes [code]review_posted[/code].
## Returns the review, or null when the group posts none.
static func review(world: SimWorld, r: RestaurantState, group: CustomerGroup) -> Review:
	var tuning: CustomerTuning = world.content.balance().customers
	if group.leave_reason == &"walkout":
		pass
	elif group.leave_reason == &"done":
		if world.rng(&"customers").randf() >= tuning.review_chance:
			return null
	else:
		return null
	var score_value: float = group.satisfaction
	var v: Review = Review.new()
	v.tick = world.tick
	v.day = world.clock.day()
	v.segment = group.segment
	v.size = group.size()
	v.score = score_value
	v.stars = stars(score_value)
	for member: Customer in group.members:
		if not member.dish.is_empty() and not v.dishes.has(member.dish):
			v.dishes.append(member.dish)
	var parts: Dictionary = components(world, r, group)
	var low: StringName = COMPONENTS[0]
	var low_value: float = parts.get(low, 1.0)
	for key: StringName in COMPONENTS:
		var value: float = parts.get(key, 1.0)
		if value < low_value:
			low_value = value
			low = key
	v.low = low
	r.reviews.append(v)
	var kept: int = r.reviews_kept_override if r.reviews_kept_override > 0 else tuning.reviews_kept
	while r.reviews.size() > kept:
		r.reviews.pop_front()
	world.events.push(CustomerFlow.EVENT_REVIEW_POSTED, group.id, {"map": String(r.map_id), "stars": v.stars,
			"score": v.score})
	return v


# --- components ----------------------------------------------------------------------------


## wait = clamp(1 − max(0, queue + wait − grace) / (2 × patience), 0, 1).
static func wait_component(_world: SimWorld, group: CustomerGroup, segment: CustomerDef) -> float:
	var tuning: CustomerTuning = _tuning(_world)
	var patience: float = segment.patience_minutes if segment != null else 0.0
	var over: float = maxf(0.0, group.queue_min + group.wait_min - tuning.wait_grace_minutes)
	if patience <= 0.0:
		return 1.0
	return clampf(1.0 - over / (2.0 * patience), 0.0, 1.0)


## The mean quality of the served members, 0 when none.
static func quality_component(group: CustomerGroup) -> float:
	var total: float = 0.0
	var n: int = 0
	for member: Customer in group.members:
		if member.served:
			total += member.quality
			n += 1
	return total / float(n) if n > 0 else 0.0


## The mean freshness / 100 of the served members, 0 when none.
static func freshness_component(group: CustomerGroup) -> float:
	var total: float = 0.0
	var n: int = 0
	for member: Customer in group.members:
		if member.served:
			total += member.freshness / 100.0
			n += 1
	return total / float(n) if n > 0 else 0.0


## price = clamp(1 − 0.5 × mean price / budget, 0, 1); 1 when nothing was served.
static func price_component(world: SimWorld, r: RestaurantState, group: CustomerGroup, segment: CustomerDef) -> float:
	var budget: int = segment.budget_per_person if segment != null else 0
	if budget <= 0:
		return 1.0
	var total: int = 0
	var n: int = 0
	for member: Customer in group.members:
		if member.served and not member.dish.is_empty():
			total += r.price_of(world, member.dish)
			n += 1
	if n == 0:
		return 1.0
	var mean: float = float(total) / float(n)
	return clampf(1.0 - 0.5 * mean / float(budget), 0.0, 1.0)


## variety = min(1, menu size / variety_full_dishes).
static func variety_component(world: SimWorld, r: RestaurantState) -> float:
	var tuning: CustomerTuning = world.content.balance().customers
	if tuning.variety_full_dishes <= 0:
		return 1.0
	return minf(1.0, float(r.menu.size()) / float(tuning.variety_full_dishes))


## seat: 1 on a preferred kind (or any), else seat_mismatch.
static func seat_component(world: SimWorld, _r: RestaurantState, group: CustomerGroup, segment: CustomerDef) -> float:
	var tuning: CustomerTuning = world.content.balance().customers
	if segment == null or group.seat_structure == 0:
		return tuning.seat_mismatch
	var structure: PlacedStructure = world.map(group.map_id).structure(group.seat_structure)
	if structure == null:
		return tuning.seat_mismatch
	var def: BuildingDef = world.content.building(structure.def_id)
	if def == null:
		return tuning.seat_mismatch
	if segment.seats.has(&"any") or segment.seats.has(def.seat_kind):
		return 1.0
	return tuning.seat_mismatch


## The customer tuning of the world.
static func _tuning(world: SimWorld) -> CustomerTuning:
	return world.content.balance().customers
