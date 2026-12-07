class_name Inventory
extends RefCounted
## The item API other systems use (GDD §8.5): count, take and put on any
## [ItemBuffer], found by map and tile. Porters and the Owner (M1-06), machines
## (M1-08), the kitchen (M1-11) and the export dock (M1-17) all go through here,
## so capacity, filters, roles and events are handled in one place.
## [codeblock]
## # what is at a tile (a storage, a plot or tank output, loose crates...)
## var holders: Array[ItemBuffer] = Inventory.holders_at(world, &"farm", cell)
## # raw-servable salmon portions of grade B or better in the shack fridge
## var b: BalanceDef = world.content.balance()
## Inventory.count_at(world, &"shack", fridge_cell, &"salmon_portion", 1, b.freshness_raw_min)
## # a porter picks up one crate and drops it into cold storage
## var crate: Array[ItemStack] = Inventory.take_at(world, &"farm", plot_cell, &"cucumber", b.crate_units)
## for s: ItemStack in crate:
##     Inventory.put_at(world, &"farm", store_cell, s)   # moves what fits; s keeps the rest
## [/codeblock]
## Grades in [code]min_grade[/code] are effective grades
## ([method Freshness.effective_grade]: one lower below 70 freshness).

## Units went into a buffer through [method put]. Entity = the buffer's owner.
## Data: [code]map, x, y, role, item, qty[/code].
const EVENT_PUT: StringName = &"items_put"
## Units left a buffer through [method take]. Entity = the buffer's owner.
## Data: [code]map, x, y, role, item, qty[/code].
const EVENT_TAKEN: StringName = &"items_taken"


## Units of [param item] in [param buffer] at effective grade >= [param min_grade]
## and freshness >= [param min_fresh].
static func count(world: SimWorld, buffer: ItemBuffer, item: StringName, min_grade: int = 0,
		min_fresh: float = 0.0) -> int:
	if buffer == null:
		return 0
	return buffer.count(item, min_grade, min_fresh, world.content.balance())


## Units of [param item] that [method put] would accept now (0 when the role,
## filters or capacity say no).
static func room(world: SimWorld, buffer: ItemBuffer, item: StringName) -> int:
	if buffer == null or not buffer.can_put() or not buffer.allows(item):
		return 0
	return buffer.room_for(item, world.content.balance().crate_units)


## Moves as many units of [param stack] into [param buffer] as its role, filters
## and capacity allow; [param stack] keeps the rest. Returns the units moved.
## Loose piles take everything.
static func put(world: SimWorld, buffer: ItemBuffer, stack: ItemStack) -> int:
	if stack == null or stack.is_empty():
		return 0
	var n: int = mini(stack.qty, room(world, buffer, stack.item))
	if n <= 0:
		return 0
	var part: ItemStack = stack.duplicate_stack()
	part.qty = n
	buffer.add(part)
	stack.qty -= n
	_report(world, EVENT_PUT, buffer, stack.item, n)
	return n


## Takes up to [param max_qty] units of [param item] that pass [method count]'s
## test from [param buffer], least fresh first. Returns the stacks taken (empty
## when the buffer's role forbids taking).
static func take(world: SimWorld, buffer: ItemBuffer, item: StringName, max_qty: int, min_grade: int = 0,
		min_fresh: float = 0.0) -> Array[ItemStack]:
	if buffer == null or not buffer.can_take() or max_qty <= 0:
		return []
	var taken: Array[ItemStack] = buffer.take(item, max_qty, min_grade, min_fresh, world.content.balance())
	var n: int = ItemStack.total(taken)
	if n > 0:
		_report(world, EVENT_TAKEN, buffer, item, n)
	return taken


# --- by tile --------------------------------------------------------------------------

## Every buffer at [param cell] of [param map_id]: the buffers of the structure on
## the building layer, then the ground layer (a plot), then the loose crates on
## the tile.
static func holders_at(world: SimWorld, map_id: StringName, cell: Vector2i) -> Array[ItemBuffer]:
	var out: Array[ItemBuffer] = []
	var grid: WorldGrid = world.map(map_id)
	if grid == null or not grid.in_bounds(cell.x, cell.y):
		return out
	var systems: Array[ItemHolderSystem] = ItemHolderSystem.of_world(world)
	for layer: int in [WorldGrid.Layer.BUILDING, WorldGrid.Layer.GROUND]:
		var id: int = grid.occupant(layer, cell.x, cell.y)
		if id == EntityStore.NONE:
			continue
		for s: ItemHolderSystem in systems:
			out.append_array(s.item_buffers(id))
	var storage: StorageSystem = StorageSystem.of(world)
	var pile: ItemBuffer = storage.loose_at(map_id, cell) if storage != null else null
	if pile != null:
		out.append(pile)
	return out


## The first buffer at [param cell] with [param role] (any role when empty), or null.
static func holder_at(world: SimWorld, map_id: StringName, cell: Vector2i, role: StringName = &"") -> ItemBuffer:
	for b: ItemBuffer in holders_at(world, map_id, cell):
		if role.is_empty() or b.role == role:
			return b
	return null


## [method count] summed over every buffer at the tile that can be taken from.
static func count_at(world: SimWorld, map_id: StringName, cell: Vector2i, item: StringName, min_grade: int = 0,
		min_fresh: float = 0.0) -> int:
	var n: int = 0
	for b: ItemBuffer in holders_at(world, map_id, cell):
		if b.can_take():
			n += count(world, b, item, min_grade, min_fresh)
	return n


## [method take] from the buffers at the tile, in [method holders_at] order,
## until [param max_qty] units are taken.
static func take_at(world: SimWorld, map_id: StringName, cell: Vector2i, item: StringName, max_qty: int,
		min_grade: int = 0, min_fresh: float = 0.0) -> Array[ItemStack]:
	var taken: Array[ItemStack] = []
	for b: ItemBuffer in holders_at(world, map_id, cell):
		var left: int = max_qty - ItemStack.total(taken)
		if left <= 0:
			break
		taken.append_array(take(world, b, item, left, min_grade, min_fresh))
	return taken


## [method put] into the structure buffers at the tile, in order (not into loose
## crates: use [method drop_loose] for that). Returns the units moved.
static func put_at(world: SimWorld, map_id: StringName, cell: Vector2i, stack: ItemStack) -> int:
	var moved: int = 0
	for b: ItemBuffer in holders_at(world, map_id, cell):
		if b.role != ItemBuffer.LOOSE and not stack.is_empty():
			moved += put(world, b, stack)
	return moved


## Puts [param stacks] down as loose crates on [param cell] of [param map_id]
## (removed structures, porters with nowhere to go). Returns false, and the
## items are lost, only in worlds without a [StorageSystem] (bare test worlds).
static func drop_loose(world: SimWorld, map_id: StringName, cell: Vector2i, stacks: Array[ItemStack],
		from_id: int = EntityStore.NONE) -> bool:
	var storage: StorageSystem = StorageSystem.of(world)
	if storage == null:
		return false
	storage.drop_loose(world, map_id, cell, stacks, from_id)
	return true


# --- whole world ----------------------------------------------------------------------

## Every buffer of every [ItemHolderSystem], in tick order then the owner's order.
static func all_buffers(world: SimWorld) -> Array[ItemBuffer]:
	var out: Array[ItemBuffer] = []
	for s: ItemHolderSystem in ItemHolderSystem.of_world(world):
		out.append_array(s.all_item_buffers())
	return out


## Every buffer on [param map_id] (haul searches).
static func buffers_on(world: SimWorld, map_id: StringName) -> Array[ItemBuffer]:
	var out: Array[ItemBuffer] = []
	for b: ItemBuffer in all_buffers(world):
		if b.map_id == map_id:
			out.append(b)
	return out


## Units of [param item] (everything when empty) in every buffer of the world.
static func total_units(world: SimWorld, item: StringName = &"") -> int:
	var n: int = 0
	for b: ItemBuffer in all_buffers(world):
		n += b.units(item)
	return n


static func _report(world: SimWorld, type: StringName, buffer: ItemBuffer, item: StringName, qty: int) -> void:
	world.events.push(type, buffer.owner_id, {"map": String(buffer.map_id), "x": buffer.cell.x, "y": buffer.cell.y,
			"role": String(buffer.role), "item": String(item), "qty": qty})
