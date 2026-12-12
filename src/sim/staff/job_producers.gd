class_name JobProducers
extends RefCounted
## Posts the jobs the world needs now, on its own (M1-06, design M1-06 §6):
## feeding and auto-harvesting stocked tanks, harvesting ready plots, watering
## dry fields and flooding dry paddies, and hauling crates from OUTPUT and LOOSE
## buffers into storage. [class StaffSystem] calls [method scan] every
## [member StaffTuning.scan_interval_ticks] ticks while its `auto_jobs` is on.
## Every post goes through [method JobBoard.post], so duplicates and cooldowns
## keep the board stable; no randomness, every loop in sorted order.

## What one source scan looks like, for [method scan] (kept across calls).
class HaulSource:
	## The map the source buffer is on.
	var map_id: StringName = &""
	## The source's cell.
	var cell: Vector2i = Vector2i.ZERO
	## The source buffer's role (OUTPUT or LOOSE).
	var role: StringName = &""
	## The source buffer's owner id (0 for a loose pile).
	var owner_id: int = 0
	## The item to carry (the source's first item by sorted id).
	var item: StringName = &""

	## Sort key: owner id, then cell row, then cell column (deterministic).
	func less_than(other: HaulSource) -> bool:
		if owner_id != other.owner_id:
			return owner_id < other.owner_id
		if cell.y != other.cell.y:
			return cell.y < other.cell.y
		return cell.x < other.cell.x


## Posts the jobs the world needs now, for every map (sorted ids), at most
## [member StaffTuning.max_posts_per_scan] in total. Returns the number of new
## posts (duplicates and cooled-down keys don't count).
static func scan(world: SimWorld, board: JobBoard, tuning: StaffTuning) -> int:
	var posted: int = 0
	var sources: Array[HaulSource] = _haul_sources(world)
	for map_id: StringName in world.map_ids():
		if posted >= tuning.max_posts_per_scan:
			break
		posted += _scan_map(world, board, tuning, map_id, sources)
	return posted


## Tanks and plots of [param map_id] (by id), then its haul posts.
static func _scan_map(world: SimWorld, board: JobBoard, tuning: StaffTuning, map_id: StringName,
		sources: Array[HaulSource]) -> int:
	var posted: int = 0
	var livestock: LivestockSystem = LivestockSystem.of(world)
	if livestock != null:
		for tank: TankState in livestock.tanks_on(map_id):
			posted += _scan_tank(world, board, tuning, tank)
	var crops: CropSystem = CropSystem.of(world)
	if crops != null:
		for plot: CropPlot in crops.plots_on(map_id):
			posted += _scan_plot(world, board, tuning, plot)
	var machines: MachineSystem = MachineSystem.of(world)
	if machines != null:
		posted += _scan_machines(world, board, tuning, machines, map_id)
		if posted < tuning.max_posts_per_scan:
			posted += _scan_feed(world, board, tuning, machines, map_id)
	for source: HaulSource in sources:
		if posted >= tuning.max_posts_per_scan:
			break
		if source.map_id == map_id:
			var target: ItemBuffer = _target_of(world, source)
			if target == null:
				continue
			if _post(world, board, tuning, Job.HAUL, map_id, source.owner_id, source.cell,
					{"item": String(source.item), "role": String(source.role),
						"to": [target.cell.x, target.cell.y], "to_owner": target.owner_id}):
				posted += 1
	return posted


## The tank's feed and auto-harvest jobs (decision 2: at least
## [member StaffTuning.auto_harvest_share] of the cohort at market weight, and
## only those fish).
static func _scan_tank(world: SimWorld, board: JobBoard, tuning: StaffTuning, tank: TankState) -> int:
	var posted: int = 0
	var b: BalanceDef = world.content.balance()
	var capacity: int = b.livestock.tank_feed_capacity
	if tank.is_stocked() and tank.feed < tuning.feed_refill_below * float(capacity):
		var feed: FeedTankCommand = FeedTankCommand.new(tank.map_id, tank.id)
		if feed.validate(world).is_empty():
			var origin: Vector2i = _structure_origin(world, tank.map_id, tank.id)
			if _post(world, board, tuning, Job.FEED, tank.map_id, tank.id, origin):
				posted += 1
	var species: SpeciesDef = null
	if tank.cohort != null:
		species = world.content.species(tank.cohort.species)
	if tank.cohort != null and species != null:
		var market_count: int = tank.cohort.count_at_or_above(species, species.market_weight_kg)
		if market_count > 0 and float(market_count) >= tuning.auto_harvest_share * float(tank.cohort.count):
			var harvest: HarvestTankCommand = HarvestTankCommand.new(tank.map_id, tank.id, species.market_weight_kg)
			if harvest.validate(world).is_empty():
				var origin: Vector2i = _structure_origin(world, tank.map_id, tank.id)
				if _post(world, board, tuning, Job.HARVEST_TANK, tank.map_id, tank.id, origin,
						{"min_kg": species.market_weight_kg}):
					posted += 1
	return posted


## The plot's harvest, water and flood jobs (decision: only the instant commands
## that validate now). The job cell is the plot's origin tile.
static func _scan_plot(world: SimWorld, board: JobBoard, tuning: StaffTuning, plot: CropPlot) -> int:
	var posted: int = 0
	var crops: CropSystem = CropSystem.of(world)
	var counts: Dictionary = crops.count_tiles(world, plot.map_id, plot.id)
	if DataRead.as_int(counts.get("ready")) > 0:
		if HarvestPlotCommand.new(plot.map_id, plot.rect.position).validate(world).is_empty():
			if _post(world, board, tuning, Job.HARVEST_PLOT, plot.map_id, plot.id, plot.rect.position):
				posted += 1
	if not plot.is_paddy():
		if not plot.well_fed and _has_dry_planted_tile(plot) \
				and WaterPlotCommand.new(plot.map_id, plot.rect.position).validate(world).is_empty():
			if _post(world, board, tuning, Job.WATER, plot.map_id, plot.id, plot.rect.position):
				posted += 1
	else:
		if _has_dry_planted_tile(plot) \
				and FloodPaddyCommand.new(plot.map_id, plot.rect.position).validate(world).is_empty():
			if _post(world, board, tuning, Job.FLOOD, plot.map_id, plot.id, plot.rect.position):
				posted += 1
	return posted


## True when the plot has a planted tile that is not wet.
static func _has_dry_planted_tile(plot: CropPlot) -> bool:
	for i: int in plot.tile_count():
		if not plot.crop[i].is_empty() and not plot.is_wet(i):
			return true
	return false


## The operate and cook jobs of [param map_id]'s machines (M1-08, design §3;
## M1-11): every machine that needs an operator and can run a batch now, by id.
## The kind is [constant Job.COOK] when the machine's def has
## [member MachineDef.operator_role] `cook`, else [constant Job.OPERATE]. A
## station's job carries the dish it makes ([constant Job.payload] `dish`); the
## rice cooker's job only goes up when it [method KitchenStations.wants_batch].
## The job cell is the machine's origin.
static func _scan_machines(world: SimWorld, board: JobBoard, tuning: StaffTuning, machines: MachineSystem,
		map_id: StringName) -> int:
	var posted: int = 0
	for m: MachineState in machines.machines_on(map_id):
		if posted >= tuning.max_posts_per_scan:
			break
		if not machines.needs_operator(world, m):
			continue
		if not KitchenStations.wants_batch(world, m):
			continue
		if machines.can_run_now(world, m.id) != "":
			continue
		var kind: StringName = _machine_job_kind(world, m)
		var payload: Dictionary = {}
		if kind == Job.COOK and KitchenStations.is_assembler(world, m):
			var r: RestaurantState = KitchenStations.restaurant_of(world, m)
			var own: Job = KitchenStations.own_job(world, m)
			var dish: StringName = KitchenStations.pick_dish(world, r, m, own.id if own != null else 0)
			if dish.is_empty():
				continue
			payload = {"dish": String(dish)}
		if _post(world, board, tuning, kind, map_id, m.id, m.origin, payload):
			posted += 1
	return posted


## The job kind of [param m]: [constant Job.COOK] for a machine whose def's
## operator role is `cook` (a kitchen station, M1-11), else [constant Job.OPERATE].
static func _machine_job_kind(world: SimWorld, m: MachineState) -> StringName:
	var def: MachineDef = MachineSystem.of(world).def_of(world, m)
	return Job.COOK if def != null and def.operator_role == &"cook" else Job.OPERATE


## The feed hauls of [param map_id]'s machines (M1-08, design §4): for each
## machine, for the input items of its first recipe (by id), when the input
## holds less than 2 × the recipe qty, a HAUL of one crate from the nearest
## STORE, OUTPUT or LOOSE buffer on the map that holds the item (Manhattan from
## the machine origin, then the lowest owner id), never its own buffer. A STORE
## buffer feeds a machine through this path only (the generic haul scan takes
## OUTPUT and LOOSE sources only), so a shelf never ping-pongs (design §4). The
## drop leg goes into the machine's input (`to_role`).
static func _scan_feed(world: SimWorld, board: JobBoard, tuning: StaffTuning, machines: MachineSystem,
		map_id: StringName) -> int:
	var posted: int = 0
	for m: MachineState in machines.machines_on(map_id):
		if posted >= tuning.max_posts_per_scan:
			break
		var recipe: RecipeDef = machines.first_recipe(world, m)
		if recipe == null:
			continue
		for amount: ItemAmount in recipe.inputs:
			if posted >= tuning.max_posts_per_scan:
				break
			if m.input.units(amount.item) >= 2 * amount.qty:
				continue
			var source: ItemBuffer = _feed_source(world, map_id, m, amount.item)
			if source == null:
				continue
			if _post(world, board, tuning, Job.HAUL, map_id, source.owner_id, source.cell,
					{"item": String(amount.item), "role": String(source.role),
							"to": [m.origin.x, m.origin.y], "to_owner": m.id, "to_role": "input"}):
				posted += 1
	return posted


## The nearest open STORE, OUTPUT or LOOSE buffer on [param map_id] that holds
## [param item] and isn't the machine's own buffer: Manhattan from the machine
## origin, then the lowest owner id. Null when there is none. A STORE buffer is
## a feed source (design §4): the main feed path, harvested fish on a shelf
## feeding the fillet station. It can't ping-pong: the generic haul scan only
## takes OUTPUT and LOOSE sources, and INPUT buffers are never sources here.
static func _feed_source(world: SimWorld, map_id: StringName, m: MachineState, item: StringName) -> ItemBuffer:
	var best: ItemBuffer = null
	var best_distance: int = 0
	for buffer: ItemBuffer in Inventory.buffers_on(world, map_id):
		if buffer.closed or buffer.owner_id == m.id or buffer.role == ItemBuffer.INPUT:
			continue
		if buffer.role != ItemBuffer.STORE and buffer.role != ItemBuffer.OUTPUT and buffer.role != ItemBuffer.LOOSE:
			continue
		if buffer.units(item) <= 0:
			continue
		var distance: int = absi(buffer.cell.x - m.origin.x) + absi(buffer.cell.y - m.origin.y)
		if best == null or distance < best_distance \
				or (distance == best_distance and buffer.owner_id < best.owner_id):
			best = buffer
			best_distance = distance
	return best


## True when [param def_id] is a machine or station def with a recipe group.
static func _is_machine(world: SimWorld, def_id: StringName) -> bool:
	var def: MachineDef = world.content.machine(def_id)
	return def != null and not def.recipe_group.is_empty()


## The haul sources of the whole world: every OUTPUT and LOOSE buffer with
## units on any map, sorted by (owner id, cell y, cell x); each carries its
## source's first item by sorted id.
static func _haul_sources(world: SimWorld) -> Array[HaulSource]:
	var out: Array[HaulSource] = []
	for map_id: StringName in world.map_ids():
		for buffer: ItemBuffer in Inventory.buffers_on(world, map_id):
			if (buffer.role != ItemBuffer.OUTPUT and buffer.role != ItemBuffer.LOOSE) or buffer.closed:
				continue
			var names: Array[StringName] = buffer.items()
			if names.is_empty() or buffer.units(names[0]) <= 0:
				continue
			var source: HaulSource = HaulSource.new()
			source.map_id = map_id
			source.cell = buffer.cell
			source.role = buffer.role
			source.owner_id = buffer.owner_id
			source.item = names[0]
			out.append(source)
	out.sort_custom(func(a: HaulSource, b: HaulSource) -> bool: return a.less_than(b))
	return out


## The nearest open STORE buffer on the source's map that has room for the item
## (decision 3): never the source's own owner, never the import hatch, nearest
## by Manhattan distance from the source cell, then the lowest owner id. A STORE
## whose [member ItemBuffer.filters] list the item ranks before the others, so
## loose compost goes to the waste bin and not the fridge (M1-11 §8). Null
## when there is none.
static func _target_of(world: SimWorld, source: HaulSource) -> ItemBuffer:
	var best: ItemBuffer = null
	var best_distance: int = 0
	var best_filtered: bool = false
	for buffer: ItemBuffer in Inventory.buffers_on(world, source.map_id):
		if buffer.role != ItemBuffer.STORE or buffer.closed or buffer.owner_id == source.owner_id:
			continue
		if Inventory.room(world, buffer, source.item) <= 0:
			continue
		var owner_structure: PlacedStructure = null
		var source_grid: WorldGrid = world.map(source.map_id)
		if source_grid != null:
			owner_structure = source_grid.structure(buffer.owner_id)
		var structure: PlacedStructure = owner_structure
		if structure == null:
			continue
		var def: BuildingDef = world.content.building(structure.def_id)
		if def != null and def.kind == &"import_hatch":
			continue
		var distance: int = absi(buffer.cell.x - source.cell.x) + absi(buffer.cell.y - source.cell.y)
		var filtered: bool = buffer.allows(source.item) and not buffer.filters.is_empty()
		if _better_target(best, best_distance, best_filtered, distance, filtered, buffer):
			best = buffer
			best_distance = distance
			best_filtered = filtered
	return best


## True when the candidate at [param distance] with filter rank [param filtered]
## beats the current best (same rank, then distance, then owner id).
static func _better_target(best: ItemBuffer, best_distance: int, best_filtered: bool,
		distance: int, filtered: bool, buffer: ItemBuffer) -> bool:
	if best == null:
		return true
	if filtered != best_filtered:
		return filtered
	if distance != best_distance:
		return distance < best_distance
	return buffer.owner_id < best.owner_id


## Posts [param job] on [param board]; true when it is a new post (a duplicate
## returns the existing id, a cooldown returns 0; only new posts count).
static func _post(world: SimWorld, board: JobBoard, tuning: StaffTuning, kind: StringName,
		map_id: StringName, target_id: int, cell: Vector2i, payload: Dictionary = {}) -> bool:
	var before: int = board.size()
	var id: int = board.post(Job.make(kind, map_id, target_id, cell, tuning, false, payload), world.tick)
	return id != 0 and board.size() > before


## The origin tile of the structure [param target_id] on [param map_id], or
## Vector2i.ZERO when it is gone.
static func _structure_origin(world: SimWorld, map_id: StringName, target_id: int) -> Vector2i:
	var grid: WorldGrid = world.map(map_id)
	if grid == null:
		return Vector2i.ZERO
	var structure: PlacedStructure = grid.structure(target_id)
	return structure.origin if structure != null else Vector2i.ZERO
