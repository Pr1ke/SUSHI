class_name CustomerMenu
extends RefCounted
## Ordering of a seated group (M1-10 design §5a): each member picks a dish the
## budget allows, weighted by the segment's likes, and gets a [class Ticket].
## Sold-out first picks are re-picked among the dishes that are not sold out.

## Picks the dish of one member (design §5a) and appends its ticket to
## [member RestaurantState.tickets]. Returns the dish, or an empty StringName
## when the member could not order (no candidate or everything sold out).
static func order(world: SimWorld, r: RestaurantState, group: CustomerGroup, member: Customer, index: int) -> StringName:
	var segment: CustomerDef = world.content.customer(group.segment)
	var budget: int = segment.budget_per_person if segment != null else 0
	var candidates: Array[StringName] = []
	for dish: StringName in r.menu:
		if r.price_of(world, dish) <= budget:
			candidates.append(dish)
	if candidates.is_empty():
		return &""
	var rng: RandomNumberGenerator = world.rng(&"customers")
	var first: StringName = _weighted_pick(world, candidates, segment, rng)
	if r.sold_out.has(first):
		member.first_pick_sold_out = true
		var open: Array[StringName] = []
		for dish: StringName in candidates:
			if not r.sold_out.has(dish):
				open.append(dish)
		if open.is_empty():
			return &""
		first = _weighted_pick(world, open, segment, rng)
	member.dish = first
	var ticket: Ticket = Ticket.new()
	ticket.id = r.next_ticket
	r.next_ticket += 1
	ticket.dish = first
	ticket.group = group.id
	ticket.member = index
	ticket.tick = world.tick
	r.tickets.append(ticket)
	member.ticket = ticket.id
	return first


## The weight of [param dish] for [param segment]: 1 + like_weight × matches,
## a like matching a dish tag or an ingredient item id equal to the like or
## starting with it plus "_" (design §5a).
static func weight_of(world: SimWorld, dish: StringName, segment: CustomerDef) -> float:
	var tuning: CustomerTuning = world.content.balance().customers
	var def: DishDef = world.content.dish(dish)
	if def == null or segment == null:
		return 1.0
	var matches: int = 0
	for like: StringName in segment.likes:
		if def.has_tag(like):
			matches += 1
			continue
		for amount: ItemAmount in def.ingredients:
			var item: String = String(amount.item)
			if item == String(like) or item.begins_with(String(like) + "_"):
				matches += 1
				break
	return 1.0 + tuning.like_weight * float(matches)


## One dish of [param candidates], picked by weight on [param rng] (design §5a).
static func _weighted_pick(world: SimWorld, candidates: Array[StringName], segment: CustomerDef,
		rng: RandomNumberGenerator) -> StringName:
	var total: float = 0.0
	var weights: Array[float] = []
	for dish: StringName in candidates:
		var weight: float = weight_of(world, dish, segment)
		weights.append(weight)
		total += weight
	var roll: float = rng.randf() * total
	var up_to: float = 0.0
	for i: int in candidates.size():
		up_to += weights[i]
		if roll <= up_to:
			return candidates[i]
	return candidates[candidates.size() - 1]
