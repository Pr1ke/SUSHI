class_name KitchenWaste
extends RefCounted
## What the kitchen wastes and what leaves it (M1-11 design §5 and §8):
## spoiled held rice and other spoiled food of a restaurant map are counted in
## [member RestaurantState.wasted] from the [constant Freshness.EVENT_SPOILED]
## events, and whole compost crates move from the restaurant's waste bin into
## the import hatch's returns buffer, where the docks carry them to the farm.
## Pure functions; [method RestaurantSystem] calls them once per tick and once
## per fast-forward step, never per sub-step.

## A menu dish is sold out / back in stock. Entity 0; data [code]map, dish[/code].
const EVENT_SOLD_OUT: StringName = &"dish_sold_out"
## Pushed when a dish that was sold out can be ordered again (same data).
const EVENT_BACK: StringName = &"dish_back"


## Counts the [constant Freshness.EVENT_SPOILED] events in [param events] of a
## restaurant map: held items ([member ItemDef.hold_hours] > 0, design §5) go to
## [member RestaurantState.wasted] `shari`, everything else to `other`.
static func count_spoiled(world: SimWorld, r: RestaurantState, events: Array[SimEvent]) -> void:
	for e: SimEvent in events:
		if e.type != Freshness.EVENT_SPOILED:
			continue
		if DataRead.as_string(e.data.get("map")) != String(r.map_id):
			continue
		var item: StringName = DataRead.as_string_name(e.data.get("item"))
		var qty: int = DataRead.as_int(e.data.get("qty"))
		var def: ItemDef = world.content.item(item)
		var key: StringName = &"shari" if def != null and def.hold_hours > 0.0 else &"other"
		r.wasted[key] = r.wasted.get(key, 0) + qty


## Moves whole compost crates from the waste bin of [param map_id] into the
## hatch returns of the same map while they fit ([method Inventory.take] then
## [method Inventory.put]; what doesn't fit stays in the bin). A bin with no
## compost or a map with no hatch does nothing.
static func empty_bin(world: SimWorld, map_id: StringName) -> void:
	var storage: StorageSystem = StorageSystem.of(world)
	var dock: DockSystem = DockSystem.of(world)
	if storage == null or dock == null:
		return
	var compost: StringName = world.content.balance().spoiled_item
	var crate_units: int = world.content.balance().crate_units
	var bin: ItemBuffer = null
	for b: ItemBuffer in storage.stores_on(map_id):
		if not b.filters.is_empty() and b.filters.has(compost):
			bin = b
			break
	if bin == null:
		return
	var returns: ItemBuffer = dock.hatch_returns(world, map_id)
	if returns == null:
		return
	while bin.units(compost) >= crate_units and Inventory.room(world, returns, compost) >= crate_units:
		var taken: Array[ItemStack] = Inventory.take(world, bin, compost, crate_units)
		if taken.is_empty():
			return
		var full: bool = false
		for stack: ItemStack in taken:   # a crate can be several stacks (grades)
			Inventory.put(world, returns, stack)
			if not stack.is_empty():
				bin.add(stack)   # what didn't fit goes back: nothing is lost
				full = true
		if full:
			return
