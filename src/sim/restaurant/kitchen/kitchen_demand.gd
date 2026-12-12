class_name KitchenDemand
extends RefCounted
## What the kitchen line still owes and what the menu can serve (M1-11 design
## §4): [method of] counts the open untaken tickets of a restaurant minus the
## unassigned plates on the pass, and [method sold_out] lists the menu dishes
## whose ingredients are not available on the restaurant's map. Pure functions;
## [RestaurantSystem] recomputes the sold-out list every scan
## ([member BalanceDef.staff] [code]scan_interval_ticks[/code]). P05b subtracts
## the plates in progress from the demand.

## A menu dish is sold out. Entity 0; data [code]map, dish[/code].
const EVENT_SOLD_OUT: StringName = &"dish_sold_out"
## Pushed when a dish that was sold out can be ordered again (same data).
const EVENT_BACK: StringName = &"dish_back"


## What the line owes per dish: +1 per open ticket with
## [member Ticket.taken] false, -1 per plate of [member RestaurantState.pass_plates]
## with [member Plate.ticket] 0, -1 per COOK job on the board of the restaurant's
## map for that dish (the plates in progress, design §4) unless it is the job
## [param exclude_job] (a station's own job doesn't hide its demand), never below
## 0 (dishes at 0 are dropped).
static func of(world: SimWorld, r: RestaurantState, exclude_job: int = 0) -> Dictionary:
	var want: Dictionary = {}
	for t: Ticket in r.tickets:
		if t.taken:
			continue
		want[t.dish] = DataRead.as_int(want.get(t.dish, 0)) + 1
	for p: Plate in r.pass_plates:
		if p.ticket == 0:
			want[p.dish] = DataRead.as_int(want.get(p.dish, 0)) - 1
	var staff: StaffSystem = StaffSystem.of(world)
	if staff != null:
		for job: Job in staff.board.jobs():
			if job.kind != Job.COOK or job.map_id != r.map_id or job.id == exclude_job:
				continue
			var dish: StringName = DataRead.as_string_name(job.payload.get("dish", &""))
			if dish.is_empty():
				continue
			want[dish] = DataRead.as_int(want.get(dish, 0)) - 1
	var out: Dictionary = {}
	for key: Variant in want:
		var n: int = DataRead.as_int(want[key])
		if n > 0:
			out[key] = n
	return out


## True when [param item] is available on [param map_id]: units > 0 in any of
## its buffers ([method Inventory.buffers_on]), or a machine on the map runs a
## recipe of its group that outputs the item and whose inputs are all available
## on the map (one level only, no recursion).
static func available(world: SimWorld, map_id: StringName, item: StringName) -> bool:
	return _available_with(world, Inventory.buffers_on(world, map_id), map_id, item)


## The menu dishes of [param r] with an ingredient that is not
## [method available] on [member RestaurantState.map_id], sorted.
static func sold_out(world: SimWorld, r: RestaurantState) -> Array[StringName]:
	var buffers: Array[ItemBuffer] = Inventory.buffers_on(world, r.map_id)
	var out: Array[StringName] = []
	for dish: StringName in r.menu:
		var def: DishDef = world.content.dish(dish)
		if def == null:
			continue
		for ing: ItemAmount in def.ingredients:
			if not _available_with(world, buffers, r.map_id, ing.item):
				out.append(dish)
				break
	out.sort()
	return out


# [method available] with the map's buffers already listed (sold_out lists them
# once for every dish; the scan runs rarely, this only keeps it cheap).
static func _available_with(world: SimWorld, buffers: Array[ItemBuffer], map_id: StringName, item: StringName) -> bool:
	for b: ItemBuffer in buffers:
		if b.units(item) > 0:
			return true
	var machines: MachineSystem = MachineSystem.of(world)
	if machines == null:
		return false
	for m: MachineState in machines.machines_on(map_id):
		var def: MachineDef = world.content.machine(m.def_id)
		if def == null:
			continue
		for recipe: RecipeDef in world.content.recipes_in_group(def.recipe_group):
			var makes: bool = false
			for produced: ItemAmount in recipe.outputs:
				if produced.item == item:
					makes = true
					break
			if not makes:
				continue
			var all: bool = true
			for need: ItemAmount in recipe.inputs:
				if _units_on(buffers, need.item) <= 0:
					all = false
					break
			if all:
				return true
	return false


# Units of [param item] in the listed buffers.
static func _units_on(buffers: Array[ItemBuffer], item: StringName) -> int:
	var n: int = 0
	for b: ItemBuffer in buffers:
		n += b.units(item)
	return n
