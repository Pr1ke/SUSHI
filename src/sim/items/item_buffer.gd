class_name ItemBuffer
extends RefCounted
## One place that holds items: a storage building, a plot's or tank's harvest
## output, a pile of loose crates on the ground, and later machine input and
## output buffers (M1-08), the export dock and the import hatch (M1-17). The
## common "item holder" every system takes from and puts to (GDD §8.5).
##
## A buffer is owned by one [ItemHolderSystem], which creates it, saves it and
## lists it in [method ItemHolderSystem.item_buffers] so [Inventory] can find it
## by tile. Other systems change it only through [Inventory] (capacity, filters,
## role and events are checked there); the owner may call [method add] and
## [method take] directly.
## [codeblock]
## var buf: ItemBuffer = Inventory.holder_at(world, &"farm", cell)
## Inventory.count(world, buf, &"salmon_portion", 1, 40.0)   # grade B+, raw-servable
## Inventory.take(world, buf, &"salmon_portion", 10)          # Array[ItemStack]
## Inventory.put(world, buf, crate)                           # units moved
## [/codeblock]
## Capacity is counted in crates ([member BalanceDef.crate_units] units of one
## item each, D15): a buffer with [member capacity] 6 holds 60 rice, or 30
## rice and 30 cucumbers, but not 55 rice and 5 cucumbers (that needs 7 crates).
## Freshness decays in the buffer's [member climate] ([Freshness]); stacks of
## the same item and grade within [constant MERGE_FRESHNESS] merge, keeping the
## lower freshness.

## Role: a storage building or fridge. Take and put.
const STORE: StringName = &"store"
## Role: something a producer fills (harvest outputs, machine outputs, the
## import hatch). Take only.
const OUTPUT: StringName = &"output"
## Role: something a consumer drains (machine inputs, the export dock). Put only.
const INPUT: StringName = &"input"
## Role: loose crates on the ground ([StorageSystem]). Take and put; no capacity.
const LOOSE: StringName = &"loose"
## Every role.
const ROLES: Array[StringName] = [STORE, OUTPUT, INPUT, LOOSE]
## Stacks of the same item and grade whose freshness differs by at most this
## much merge into one (keeping the lower freshness).
const MERGE_FRESHNESS: float = 1.0

## Entity id of the structure it belongs to ([constant EntityStore.NONE] for loose crates).
var owner_id: int = EntityStore.NONE
## Map it lies on.
var map_id: StringName = &""
## The tile it is addressed by: the structure's origin, or the loose pile's tile.
var cell: Vector2i = Vector2i.ZERO
## One of [constant ROLES].
var role: StringName = STORE
## [constant Freshness.AMBIENT], [constant Freshness.COLD] or [constant Freshness.FREEZER].
var climate: StringName = Freshness.AMBIENT
## Crates it holds; 0 means no limit.
var capacity: int = 0
## Item ids it accepts through [method Inventory.put]; empty means everything.
var filters: Array[StringName] = []
## The items, in arrival order.
var stacks: Array[ItemStack] = []
## True once the owner removed it (its structure is gone): [Inventory] no longer
## takes from or puts into it. Not saved.
var closed: bool = false


## A new empty buffer.
static func create(p_role: StringName, p_map: StringName, p_cell: Vector2i, p_owner: int = EntityStore.NONE,
		p_climate: StringName = Freshness.AMBIENT, p_capacity: int = 0) -> ItemBuffer:
	var b: ItemBuffer = ItemBuffer.new()
	b.role = p_role
	b.map_id = p_map
	b.cell = p_cell
	b.owner_id = p_owner
	b.climate = p_climate
	b.capacity = maxi(p_capacity, 0)
	return b


## True when it holds nothing.
func is_empty() -> bool:
	return stacks.is_empty()


## True when other systems may take from it (every role but [constant INPUT]).
func can_take() -> bool:
	return role != INPUT and not closed


## True when other systems may put into it (every role but [constant OUTPUT]).
func can_put() -> bool:
	return role != OUTPUT and not closed


## True when its filters let [param item] in.
func allows(item: StringName) -> bool:
	return filters.is_empty() or filters.has(item)


## Units of [param item] held, or of everything when it is empty.
func units(item: StringName = &"") -> int:
	var n: int = 0
	for s: ItemStack in stacks:
		if item.is_empty() or s.item == item:
			n += s.qty
	return n


## The distinct item ids held, sorted by name.
func items() -> Array[StringName]:
	var names: Array[String] = []
	for s: ItemStack in stacks:
		if not names.has(String(s.item)):
			names.append(String(s.item))
	names.sort()
	var out: Array[StringName] = []
	for n: String in names:
		out.append(StringName(n))
	return out


## Crates in use: each item takes ceil(units / [param crate_units]) crates.
func crates_used(crate_units: int) -> int:
	var n: int = 0
	for item: StringName in items():
		n += _crates(units(item), crate_units)
	return n


## Units of [param item] that still fit (capacity only; see [method allows] for
## filters). A large number when there is no limit.
func room_for(item: StringName, crate_units: int) -> int:
	if capacity <= 0:
		return 1 << 30
	var own: int = units(item)
	var others: int = crates_used(crate_units) - _crates(own, crate_units)
	return maxi((capacity - others) * maxi(crate_units, 1) - own, 0)


## Units of [param item] at effective grade >= [param min_grade] and freshness >=
## [param min_fresh]. With [param b] the grade is [method Freshness.effective_grade];
## without it, the stored grade.
func count(item: StringName, min_grade: int = 0, min_fresh: float = 0.0, b: BalanceDef = null) -> int:
	var n: int = 0
	for s: ItemStack in stacks:
		if _matches(s, item, min_grade, min_fresh, b):
			n += s.qty
	return n


## Adds a copy of [param stack] with no checks (owners filling their own buffer,
## spoilage, loose crates), merging it into a close stack.
func add(stack: ItemStack) -> void:
	if stack == null or stack.is_empty():
		return
	for s: ItemStack in stacks:
		if s.can_merge(stack, MERGE_FRESHNESS):
			s.qty += stack.qty
			s.freshness = minf(s.freshness, stack.freshness)
			return
	stacks.append(stack.duplicate_stack())


## Removes up to [param max_qty] units of [param item] that pass the same test as
## [method count], least fresh first (so older stock leaves first), with no role
## check. Returns the stacks removed.
func take(item: StringName, max_qty: int, min_grade: int = 0, min_fresh: float = 0.0,
		b: BalanceDef = null) -> Array[ItemStack]:
	var order: Array[int] = []
	for i: int in stacks.size():
		if _matches(stacks[i], item, min_grade, min_fresh, b):
			order.append(i)
	order.sort_custom(func(x: int, y: int) -> bool:
		return stacks[x].freshness < stacks[y].freshness or (stacks[x].freshness == stacks[y].freshness and x < y))
	var taken: Array[ItemStack] = []
	var left: int = max_qty
	for i: int in order:
		if left <= 0:
			break
		var s: ItemStack = stacks[i]
		var part: ItemStack = s.duplicate_stack()
		part.qty = mini(left, s.qty)
		s.qty -= part.qty
		left -= part.qty
		taken.append(part)
	_prune()
	return taken


## Removes and returns everything (removing a structure, emptying a pile).
func take_all() -> Array[ItemStack]:
	var out: Array[ItemStack] = stacks
	stacks = []
	return out


## The saved form of [member stacks] (owners that save only their items).
func stacks_to_save() -> Array:
	var out: Array = []
	for s: ItemStack in stacks:
		out.append(s.to_save_dict())
	return out


## Reads [method stacks_to_save] output (or plain [method ItemStack.to_dict]
## lists from older saves) into [member stacks].
func stacks_from_save(value: Variant) -> void:
	stacks = []
	for entry: Variant in DataRead.as_array(value):
		var s: ItemStack = ItemStack.from_dict(DataRead.as_dict(entry))
		if not s.is_empty():
			stacks.append(s)


## The whole buffer as JSON-safe data.
func to_dict() -> Dictionary:
	var filter_list: Array = []
	for f: StringName in filters:
		filter_list.append(String(f))
	return {"owner": owner_id, "map": String(map_id), "cell": [cell.x, cell.y], "role": String(role),
			"climate": String(climate), "capacity": capacity, "filters": filter_list, "stacks": stacks_to_save()}


## Rebuilds a buffer from [method to_dict].
static func from_dict(data: Dictionary) -> ItemBuffer:
	var c: Array = DataRead.as_array(data.get("cell"))
	var p_cell: Vector2i = Vector2i(DataRead.as_int(c[0]), DataRead.as_int(c[1])) if c.size() == 2 else Vector2i.ZERO
	var b: ItemBuffer = create(DataRead.as_string_name(data.get("role"), STORE), DataRead.as_string_name(data.get("map")),
			p_cell, DataRead.as_int(data.get("owner"), EntityStore.NONE),
			DataRead.as_string_name(data.get("climate"), Freshness.AMBIENT), DataRead.as_int(data.get("capacity")))
	for f: Variant in DataRead.as_array(data.get("filters")):
		b.filters.append(DataRead.as_string_name(f))
	b.stacks_from_save(data.get("stacks"))
	return b


func _matches(s: ItemStack, item: StringName, min_grade: int, min_fresh: float, b: BalanceDef) -> bool:
	if s.item != item or s.is_empty() or s.freshness < min_fresh:
		return false
	var grade: int = Freshness.effective_grade(s, b) if b != null else s.grade
	return grade >= min_grade


func _prune() -> void:
	var kept: Array[ItemStack] = []
	for s: ItemStack in stacks:
		if not s.is_empty():
			kept.append(s)
	stacks = kept


## Crates one [param n] units of a single item take: ceil(units /
## [param crate_units]). Public for whole-buffer checks (design M1-08:
## [method MachineRules.output_fits]).
static func crates_for(n: int, crate_units: int) -> int:
	return _crates(n, crate_units)


static func _crates(n: int, crate_units: int) -> int:
	var per: int = maxi(crate_units, 1)
	@warning_ignore("integer_division")
	return (n + per - 1) / per
