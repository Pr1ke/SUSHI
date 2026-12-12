class_name Freshness
extends RefCounted
## Freshness rules (GDD §8.5, CONTENT §6), as pure functions.
##
## - Freshness runs from 100 to 0. How fast depends on the item's
##   [member ItemDef.decay] class and the climate of the [ItemBuffer] it sits in:
##   raw seafood reaches 0 after [member BalanceDef.freshness_hours_ambient] (24 h)
##   at ambient and [member BalanceDef.freshness_hours_cold] (96 h, ×0.25) in cold
##   storage; produce decays at [member BalanceDef.produce_decay_factor] of that;
##   [code]none[/code] items never decay; items with a hold
##   ([member ItemDef.hold_hours] > 0, like shari) reach 0 after their hold in
##   every climate but the freezer; anything in a freezer never decays.
## - Steps ([enum Step]): at or above [member BalanceDef.freshness_full_grade_min]
##   (70) no penalty; below it the item counts one grade lower
##   ([method effective_grade]); below [member BalanceDef.freshness_raw_min] (40) it
##   can't be served raw ([method can_serve_raw]); at 0 it is spoiled and turns
##   into [member BalanceDef.spoiled_item] (compost), unit for unit
##   ([method decay_buffer]).
## [codeblock]
## Freshness.effective_grade(stack, world.content.balance())   # 0 = C .. 3 = S
## Freshness.can_serve_raw(stack, world.content.balance())
## Freshness.hours_left(world.content, stack, &"cold")          # for the inspector
## [/codeblock]
## The stored [member ItemStack.grade] never changes; the freshness penalty is
## derived, so it can't be applied twice.

## Freshness bands, from best to worst.
enum Step { FRESH, AGING, OLD, SPOILED }
## Climate of shelves, plot and tank outputs, loose crates and machine buffers.
const AMBIENT: StringName = &"ambient"
## Climate of cold storage and fridges (×0.25 decay).
const COLD: StringName = &"cold"
## Climate of freezers: no decay.
const FREEZER: StringName = &"freezer"
## Freshness at or below this counts as 0 (spoiled). Absorbs the rounding of
## thousands of small per-tick steps.
const SPOILED_AT: float = 0.000001
## Event pushed when stacks spoil (entity = the buffer's owner). Data:
## [code]map, x, y, item, qty, into[/code] (the compost item).
const EVENT_SPOILED: StringName = &"items_spoiled"


## Freshness points [param item] loses per game minute in [param climate]
## (an unknown climate counts as ambient). 0 for items that don't decay. Items
## with a hold ([member ItemDef.hold_hours] > 0 and decay [code]none[/code],
## like shari) lose [code]100 / (hold_hours × 60)[/code] in every climate but
## the freezer (design M1-11 §5): they reach 0 after their hold and spoil.
static func loss_per_minute(content: ContentDB, item: StringName, climate: StringName) -> float:
	var def: ItemDef = content.item(item)
	if def == null or climate == FREEZER:
		return 0.0
	if def.decay == &"none":
		if def.hold_hours <= 0.0:
			return 0.0
		return 100.0 / (def.hold_hours * 60.0)
	var b: BalanceDef = content.balance()
	var hours: float = b.freshness_hours_cold if climate == COLD else b.freshness_hours_ambient
	var rate: float = 100.0 / (hours * 60.0)
	if def.decay == &"produce":
		rate *= b.produce_decay_factor
	return rate


## The [enum Step] of [param freshness].
static func step(freshness: float, b: BalanceDef) -> Step:
	if freshness <= SPOILED_AT:
		return Step.SPOILED
	if freshness < b.freshness_raw_min:
		return Step.OLD
	if freshness < b.freshness_full_grade_min:
		return Step.AGING
	return Step.FRESH


## The grade [param stack] counts as now: its grade, one lower (not below C)
## once its freshness is under [member BalanceDef.freshness_full_grade_min].
static func effective_grade(stack: ItemStack, b: BalanceDef) -> int:
	if stack.freshness < b.freshness_full_grade_min:
		return maxi(stack.grade - 1, 0)
	return stack.grade


## True when [param stack] may go into a raw dish (freshness at or above
## [member BalanceDef.freshness_raw_min]). Older items only suit cooked dishes or feed.
static func can_serve_raw(stack: ItemStack, b: BalanceDef) -> bool:
	return stack.freshness >= b.freshness_raw_min


## Game hours until [param stack] spoils in [param climate]; INF when it doesn't decay.
static func hours_left(content: ContentDB, stack: ItemStack, climate: StringName) -> float:
	var rate: float = loss_per_minute(content, stack.item, climate)
	if rate <= 0.0:
		return INF
	return maxf(stack.freshness, 0.0) / rate / 60.0


## Ages every stack of [param buffer] by [param minutes] in the buffer's
## climate. Stacks that reach 0 become [member BalanceDef.spoiled_item] in the
## same buffer (ignoring its capacity and filters, so nothing is lost) and push
## [constant EVENT_SPOILED]. Returns the units that spoiled, and adds them per
## item id to [param tally] when one is given.
static func decay_buffer(world: SimWorld, buffer: ItemBuffer, minutes: float,
		tally: Dictionary[StringName, int] = {}) -> int:
	if buffer.stacks.is_empty() or buffer.climate == FREEZER:
		return 0
	var spoiled: Array[ItemStack] = []
	var kept: Array[ItemStack] = []
	for s: ItemStack in buffer.stacks:
		var rate: float = loss_per_minute(world.content, s.item, buffer.climate)
		if rate > 0.0:
			s.freshness = maxf(s.freshness - rate * minutes, 0.0)
			if s.freshness <= SPOILED_AT:
				spoiled.append(s)
				continue
		kept.append(s)
	if spoiled.is_empty():
		return 0
	buffer.stacks = kept
	var into: StringName = world.content.balance().spoiled_item
	var units: int = 0
	for s: ItemStack in spoiled:
		units += s.qty
		var before: int = tally.get(s.item, 0)
		tally[s.item] = before + s.qty
		buffer.add(ItemStack.of(into, s.qty, 0))
		world.events.push(EVENT_SPOILED, buffer.owner_id, {"map": String(buffer.map_id), "x": buffer.cell.x,
				"y": buffer.cell.y, "item": String(s.item), "qty": s.qty, "into": String(into)})
	return units
