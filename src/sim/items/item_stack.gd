class_name ItemStack
extends RefCounted
## A quantity of one item type at one quality grade and freshness: the unit
## that harvests, machines, storage and belts pass around (GDD §8.5).
##
## Minimal shared contract, added by the orchestrator so M1-01 (livestock) and
## M1-03 (crops) produce the same thing. M1-05 owns items and extends this
## class (freshness decay, storage, the inventory API). Keep the fields and
## the dictionary form stable: saves and other systems depend on them.

## The item id from [code]data/items.json[/code], for example [code]&"salmon"[/code].
var item: StringName = &""
## How many units. Never negative.
var qty: int = 0
## Quality grade index into [constant BalanceDef.GRADES]: 0 = C, 1 = B, 2 = A, 3 = S.
var grade: int = 1
## Freshness from 0 (spoiled) to 100 (fresh). Items that don't decay stay at 100.
var freshness: float = 100.0


## A stack of [param p_qty] units of [param p_item].
static func of(p_item: StringName, p_qty: int, p_grade: int = 1, p_freshness: float = 100.0) -> ItemStack:
	var stack: ItemStack = ItemStack.new()
	stack.item = p_item
	stack.qty = maxi(0, p_qty)
	stack.grade = clampi(p_grade, 0, BalanceDef.GRADES.size() - 1)
	stack.freshness = clampf(p_freshness, 0.0, 100.0)
	return stack


## True when nothing is left.
func is_empty() -> bool:
	return qty <= 0


## True when [param other] can merge into this stack: same item and grade, and
## freshness within [param fresh_tolerance].
func can_merge(other: ItemStack, fresh_tolerance: float = 0.0) -> bool:
	return other != null and other.item == item and other.grade == grade \
		and absf(other.freshness - freshness) <= fresh_tolerance


## An independent copy.
func duplicate_stack() -> ItemStack:
	return ItemStack.of(item, qty, grade, freshness)


## The saved form.
func to_dict() -> Dictionary:
	return {"item": String(item), "qty": qty, "grade": grade, "freshness": freshness}


## Rebuilds a stack from [method to_dict].
static func from_dict(data: Dictionary) -> ItemStack:
	return ItemStack.of(
		DataRead.as_string_name(data.get("item")),
		DataRead.as_int(data.get("qty")),
		DataRead.as_int(data.get("grade"), 1),
		DataRead.as_float(data.get("freshness"), 100.0))
