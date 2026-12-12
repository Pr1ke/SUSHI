class_name KitchenStations
extends RefCounted
## The kitchen stations as the dish makers of the line (M1-11 design §4): a
## station (a machine whose [member MachineDef.recipe_group] is some
## [member DishDef.station]) makes the menu dishes of its group, chosen by the
## line's demand ([method KitchenDemand.of], minus the COOK jobs on the board),
## its inputs, the clean plates and the pass room. The rice cooker is no
## assembler: it cooks shari only when the map runs low and opening is near
## ([method wants_shari]). Pure static helpers over world state.

## The in-memory dish recipes, cached per restaurant menu and content instance
## ([method recipes_for]); cleared whenever the content database changes.
static var _recipes: Dictionary[StringName, Array] = {}
## The [method SimWorld.content] instance the cache above was built with.
static var _content_id: int = 0


## True when some dish's [member DishDef.station] is [param m]'s recipe group:
## a station makes plates, a machine (the rice cooker) makes items.
static func is_assembler(world: SimWorld, m: MachineState) -> bool:
	for dish: DishDef in world.content.all_dishes():
		if not dish.station.is_empty() and dish.station == _group(world, m):
			return true
	return false


## The restaurant [param m] stands in, or null (off a restaurant map).
static func restaurant_of(world: SimWorld, m: MachineState) -> RestaurantState:
	var system: RestaurantSystem = RestaurantSystem.of(world)
	return system.restaurant(m.map_id) if system != null else null


## The COOK job of [param m] on the staff board (posted or reserved), or null.
static func own_job(world: SimWorld, m: MachineState) -> Job:
	var staff: StaffSystem = StaffSystem.of(world)
	if staff == null:
		return null
	for job: Job in staff.board.jobs():
		if job.kind == Job.COOK and job.map_id == m.map_id and job.target_id == m.id:
			return job
	return null


## One in-memory [class RecipeDef] per menu dish of [param m]'s group (id = the
## dish id, inputs = its ingredients, no outputs), sorted by id. Cached per
## restaurant menu and content instance.
static func recipes_for(world: SimWorld, r: RestaurantState, m: MachineState) -> Array[RecipeDef]:
	var group: StringName = _group(world, m)
	var key: StringName = _cache_key(world, r, group)
	var cached: Array = DataRead.as_array(_recipes.get(key, []))
	if not cached.is_empty():
		var hit: Array[RecipeDef] = []
		hit.assign(cached)
		return hit
	var out: Array[RecipeDef] = []
	for dish: StringName in r.menu:
		var def: DishDef = world.content.dish(dish)
		if def == null or def.station != group:
			continue
		var recipe: RecipeDef = RecipeDef.new()
		recipe.id = dish
		recipe.name = def.name
		recipe.group = group
		recipe.inputs = def.ingredients.duplicate()
		out.append(recipe)
	out.sort_custom(func(a: RecipeDef, b: RecipeDef) -> bool: return a.id < b.id)
	_recipes[key] = out
	return out


## True when [param m]'s input holds every ingredient of [param dish] in qty:
## for a raw dish, the ingredients that decay count only stacks with freshness
## at or above [member BalanceDef.freshness_raw_min].
static func has_dish_inputs(world: SimWorld, m: MachineState, dish: StringName) -> bool:
	var def: DishDef = world.content.dish(dish)
	if def == null:
		return false
	var b: BalanceDef = world.content.balance()
	for ing: ItemAmount in def.ingredients:
		if m.input.count(ing.item, 0, min_freshness(world, def, ing.item), b) < ing.qty:
			return false
	return true


## The lowest freshness a stack of [param item] needs to go into [param dish]
## (design M1-11 §5): [member BalanceDef.freshness_raw_min] for the decaying
## ingredients of a raw dish, 0 otherwise (hold-only items such as shari, and
## every ingredient of a cooked or veg dish).
static func min_freshness(world: SimWorld, dish: DishDef, item: StringName) -> float:
	if not dish.has_tag(&"raw"):
		return 0.0
	var def: ItemDef = world.content.item(item)
	if def != null and def.decay == &"none":
		return 0.0
	return world.content.balance().freshness_raw_min


## The status of assembler [param m] when no cook is working at it (design M1-11
## §4 on M1-08's rules): a dish it can make now is IDLE, or NO_STAFF while its
## cook job waits unreserved; demand for its dishes without the inputs is
## NO_INPUT; no demand at all is IDLE (plates are made to order).
static func status(world: SimWorld, m: MachineState) -> StringName:
	var r: RestaurantState = restaurant_of(world, m)
	if r == null:
		return MachineState.IDLE
	var own: Job = own_job(world, m)
	var own_id: int = own.id if own != null else 0
	if not pick_dish(world, r, m, own_id).is_empty():
		return MachineState.NO_STAFF if own != null and own.reserved_by == 0 else MachineState.IDLE
	var want: Dictionary = KitchenDemand.of(world, r, own_id)
	for recipe: RecipeDef in recipes_for(world, r, m):
		if DataRead.as_int(want.get(recipe.id, 0)) > 0 and not has_dish_inputs(world, m, recipe.id):
			return MachineState.NO_INPUT
	return MachineState.IDLE


## The dish of [param m]'s station to make now: the dish of
## [method recipes_for] with the highest demand ([method KitchenDemand.of],
## without the job [param exclude_job]) above 0 whose inputs are there; ties go
## by dish id. Empty when there is no restaurant, the debug stub pass stands for
## the kitchen, no clean plates, the pass is full or nothing is in demand.
static func pick_dish(world: SimWorld, r: RestaurantState, m: MachineState, exclude_job: int = 0) -> StringName:
	if r == null or not r.stub_pass.is_empty() or r.clean_plates <= 0:
		return &""
	var kitchen: KitchenTuning = world.content.balance().kitchen
	if r.pass_plates.size() >= kitchen.pass_slots:
		return &""
	var want: Dictionary = KitchenDemand.of(world, r, exclude_job)
	if want.is_empty():
		return &""
	var best: StringName = &""
	var best_demand: int = 0
	for recipe: RecipeDef in recipes_for(world, r, m):
		var demand: int = DataRead.as_int(want.get(recipe.id, 0))
		if demand <= 0 or not has_dish_inputs(world, m, recipe.id):
			continue
		if demand > best_demand or (demand == best_demand and (best.is_empty() or recipe.id < best)):
			best = recipe.id
			best_demand = demand
	return best


## True when the rice cooker ([param m]: a cook-role machine that is not an
## assembler) should cook shari now: fewer than [member KitchenTuning.shari_target]
## shari units on its map and its restaurant open now or opening within
## [member KitchenTuning.prep_lead_minutes] minutes. False off restaurant maps.
static func wants_shari(world: SimWorld, m: MachineState) -> bool:
	var r: RestaurantState = restaurant_of(world, m)
	if r == null:
		return false
	var kitchen: KitchenTuning = world.content.balance().kitchen
	var shari: int = 0
	for buffer: ItemBuffer in Inventory.buffers_on(world, m.map_id):
		shari += buffer.units(&"shari")
	if shari >= kitchen.shari_target:
		return false
	var minute: int = world.clock.minute_of_day_whole()
	return RestaurantHours.opens_within(r.opening_hours, minute, kitchen.prep_lead_minutes)


## True when the cook job of [param m] may be posted at all: any machine that is
## not a cook-role non-assembler on a restaurant map (the rice cooker gate), or
## when it [method wants_shari].
static func wants_batch(world: SimWorld, m: MachineState) -> bool:
	var def: MachineDef = world.content.machine(m.def_id)
	if def == null or def.operator_role != &"cook" or is_assembler(world, m):
		return true
	return restaurant_of(world, m) == null or wants_shari(world, m)


# The recipe group of [param m] ([code]&""[/code] without one).
static func _group(world: SimWorld, m: MachineState) -> StringName:
	var def: MachineDef = world.content.machine(m.def_id)
	return def.recipe_group if def != null else &""


# The cache key of [method recipes_for]: the content instance, the map, the menu
# and the group.
static func _cache_key(world: SimWorld, r: RestaurantState, group: StringName) -> StringName:
	var content_id: int = world.content.get_instance_id()
	if content_id != _content_id:
		_content_id = content_id
		_recipes.clear()
	var names: PackedStringArray = PackedStringArray()
	for dish: StringName in r.menu:
		names.append(String(dish))
	return StringName("%d|%s|%s|%s" % [content_id, String(r.map_id), ",".join(names), String(group)])
