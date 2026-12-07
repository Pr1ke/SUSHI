class_name LivestockSystem
extends ItemHolderSystem
## Tanks and the fish in them (GDD §8.2, TECH §3.3 slot 5). Owns one [TankState]
## per placed [code]container[/code] building on every map, keyed by the
## structure's entity id. The rules live in [LivestockModel]; the placeholder
## water supply in [WaterLink].
## [codeblock]
## var ls: LivestockSystem = LivestockSystem.of(world)
## var tank: TankState = ls.tank(id)        # water, feed, cohort, output
## tank.cohort.count; tank.cohort.mean_size_fraction(); tank.water.oxygen
## ls.condition_report(world, id)           # need factors, limiting need, grade
## ls.take_output(id, &"salmon", 5)         # harvested fish, for hauling
## [/codeblock]
## Tanks are found on the grid: on the first tick, after a load, and whenever a
## structure is placed or removed (starting structures push no events). The
## commands ([StockFryCommand], [FeedTankCommand], [HarvestTankCommand],
## [WaterChangeCommand]) call the action methods here; jobs (M1-06) and machines
## (M1-15 auto-feeder) can call them too.

## System id (and save key).
const ID: StringName = &"livestock"
## RNG stream for sickness rolls.
const RNG_STREAM: StringName = &"livestock"
## Feed went into a tank. Data: [code]map, item, amount, hopper[/code].
const EVENT_FED: StringName = &"fed"
## Fish were harvested into the tank's output. Data: [code]map, species, fish,
## item, qty, grade, avg_kg, partial[/code].
const EVENT_HARVESTED: StringName = &"harvested"
## Stress crossed [member LivestockTuning.stress_warning]. Data: [code]map,
## species, stress, cause[/code] (a [constant LivestockModel.NEEDS] name or [code]hunger[/code]).
const EVENT_STRESS_WARNING: StringName = &"stress_warning"
## Fish died or were lost. Data: [code]map, species, count, remaining, reason[/code]
## ([code]health[/code], or [code]removed[/code] when the tank was taken away).
const EVENT_FISH_LOST: StringName = &"fish_lost"
## Fry were stocked. Data: [code]map, species, count[/code].
const EVENT_STOCKED: StringName = &"stocked"
## A manual water change. Data: [code]map, fraction[/code].
const EVENT_WATER_CHANGED: StringName = &"water_changed"
## The cohort fell sick. Data: [code]map, species, pathogens[/code].
const EVENT_SICK: StringName = &"fish_sick"
## Building kind this system tracks.
const CONTAINER_KIND: StringName = &"container"
## Fast-forward sub-step, game minutes (keeps the explicit integration stable).
const FF_SUBSTEP_MIN: float = 5.0

## The tanks by structure id, ascending. Read through [method tank].
var tanks: Dictionary[int, TankState] = {}
## Fish lost since the world began (all reasons).
var fish_lost_total: int = 0
## Fish harvested since the world began.
var fish_harvested_total: int = 0

var _dirty: bool = true


## See [method SimSystem.system_id].
func system_id() -> StringName:
	return ID


## See [method SimSystem.order].
func order() -> int:
	return TickOrder.LIVESTOCK


## See [method SimSystem.tick].
func tick(world: SimWorld, dt_min: float) -> void:
	_refresh_if_needed(world)
	for id: int in tanks:
		LivestockModel.advance(world, tanks[id], dt_min, 1.0)


## Aggregate step (TECH §7): the live rules in [constant FF_SUBSTEP_MIN] sub-steps,
## with growth scaled by [member LivestockTuning.ff_efficiency], so catch-up never
## grows fish faster than live play.
func fast_forward(world: SimWorld, dt_min: float) -> void:
	_refresh_if_needed(world)
	var efficiency: float = world.content.balance().livestock.ff_efficiency
	var remaining: float = dt_min
	while remaining > 0.000001:
		var step: float = minf(FF_SUBSTEP_MIN, remaining)
		for id: int in tanks:
			LivestockModel.advance(world, tanks[id], step, efficiency)
		remaining -= step


## See [method SimSystem.save_state].
func save_state() -> Dictionary:
	var list: Array = []
	for id: int in tanks:
		list.append(tanks[id].to_dict())
	return {"tanks": list, "fish_lost_total": fish_lost_total, "fish_harvested_total": fish_harvested_total}


## See [method SimSystem.load_state]. The water links are rebuilt on the next tick.
func load_state(data: Dictionary) -> void:
	tanks = {}
	for entry: Variant in DataRead.as_array(data.get("tanks")):
		var t: TankState = TankState.from_dict(DataRead.as_dict(entry))
		tanks[t.id] = t
	fish_lost_total = DataRead.as_int(data.get("fish_lost_total"))
	fish_harvested_total = DataRead.as_int(data.get("fish_harvested_total"))
	_dirty = true


## The livestock system of [param world], or null (bare test worlds).
static func of(world: SimWorld) -> LivestockSystem:
	return world.system(ID) as LivestockSystem


## See [method ItemHolderSystem.item_buffers]: a tank's harvest output (M1-05).
func item_buffers(structure_id: int) -> Array[ItemBuffer]:
	var out: Array[ItemBuffer] = []
	if tanks.has(structure_id):
		out.append(tanks[structure_id].output)
	return out


## See [method ItemHolderSystem.all_item_buffers]: every tank's output, by tank id.
func all_item_buffers() -> Array[ItemBuffer]:
	var out: Array[ItemBuffer] = []
	for id: int in tanks:
		out.append(tanks[id].output)
	return out


# --- queries ------------------------------------------------------------------------

## The tank with structure id [param id], or null.
func tank(id: int) -> TankState:
	return tanks.get(id, null)


## Every tank id, ascending.
func tank_ids() -> Array[int]:
	var ids: Array[int] = []
	ids.assign(tanks.keys())
	return ids


## The tanks on map [param map_id], by ascending id.
func tanks_on(map_id: StringName) -> Array[TankState]:
	var out: Array[TankState] = []
	for id: int in tanks:
		if tanks[id].map_id == map_id:
			out.append(tanks[id])
	return out


## Fish in every tank.
func total_fish() -> int:
	var n: int = 0
	for id: int in tanks:
		n += tanks[id].fish_count()
	return n


## Fish weight in every tank, kg.
func total_biomass_kg(world: SimWorld) -> float:
	var kg: float = 0.0
	for id: int in tanks:
		var c: Cohort = tanks[id].cohort
		var sp: SpeciesDef = world.content.species(c.species) if c != null else null
		if sp != null:
			kg += c.biomass_kg(sp)
	return kg


## Fish at market size in every tank.
func total_market_ready(world: SimWorld) -> int:
	var n: int = 0
	for id: int in tanks:
		var c: Cohort = tanks[id].cohort
		var sp: SpeciesDef = world.content.species(c.species) if c != null else null
		if sp != null:
			n += c.count_at_or_above(sp, sp.market_weight_kg)
	return n


## How many fish of [param species] fit in tank [param t]: the species' round-tank
## capacity scaled by the container's volume.
func capacity(world: SimWorld, t: TankState, species: StringName) -> int:
	var sp: SpeciesDef = world.content.species(species)
	var def: BuildingDef = world.content.building(t.def_id) if t != null else null
	if sp == null or def == null:
		return 0
	var ref: float = world.content.balance().livestock.capacity_reference_volume_m3
	return floori(float(sp.tank_capacity) * def.volume_m3 / ref + 0.000001)


## Feed units tank [param t]'s hopper can still take.
func feed_space(world: SimWorld, t: TankState) -> float:
	if t == null:
		return 0.0
	return maxf(float(world.content.balance().livestock.tank_feed_capacity) - t.feed, 0.0)


## The grade (0 = C .. 3 = S) the fish in tank [param id] would harvest at now, or -1.
func grade_of(world: SimWorld, id: int) -> int:
	var t: TankState = tank(id)
	if t == null or not t.is_stocked():
		return -1
	var score: float = t.cohort.avg_condition() * LivestockModel.FEED_QUALITY
	return world.content.balance().livestock.grade_for(score)


## For inspectors and alerts: [code]{"factors": {need: 0..1}, "limiting": need,
## "condition": 0..1, "fed": bool, "grade": int, "connected": bool}[/code].
## Empty when the tank is unknown or empty.
func condition_report(world: SimWorld, id: int) -> Dictionary:
	var t: TankState = tank(id)
	var sp: SpeciesDef = world.content.species(t.cohort.species) if t != null and t.is_stocked() else null
	if sp == null:
		return {}
	var factors: PackedFloat32Array = LivestockModel.need_factors(sp, t.water, world.content.balance())
	var named: Dictionary = {}
	for i: int in LivestockModel.NEEDS.size():
		named[String(LivestockModel.NEEDS[i])] = factors[i]
	var worst: int = LivestockModel.limiting_need(factors)
	return {"factors": named, "limiting": String(LivestockModel.NEEDS[worst]), "condition": factors[worst],
			"fed": t.feed > 0.0 or sp.feed_item.is_empty(), "grade": grade_of(world, id), "connected": t.connected}


# --- actions (commands, jobs and machines call these) -----------------------------------

## The tank of structure [param id] on [param map_id], created on demand (a
## command can run before the first scan). Null when that isn't a container.
func ensure_tank(world: SimWorld, map_id: StringName, id: int) -> TankState:
	var t: TankState = peek_tank(world, map_id, id)
	if t != null and not tanks.has(id):
		tanks[id] = t
		_sort_tanks()
	return t


## Tank [param id] on [param map_id] as it is now, without registering it: the
## registered state, or a fresh empty tank (water link included) when the system
## hasn't seen it yet. Null when that isn't a container. For validation.
func peek_tank(world: SimWorld, map_id: StringName, id: int) -> TankState:
	if tanks.has(id):
		return tanks[id]
	var grid: WorldGrid = world.map(map_id)
	var s: PlacedStructure = grid.structure(id) if grid != null else null
	if s == null or not is_container(world, s.def_id):
		return null
	var t: TankState = _new_tank(world, map_id, s)
	WaterLink.refresh(world, grid, s, t)
	return t


## Puts up to [param amount] feed units into tank [param id]'s hopper. Returns
## the amount accepted and pushes [constant EVENT_FED] when it is above 0.
func add_feed(world: SimWorld, id: int, amount: float) -> float:
	var t: TankState = tank(id)
	if t == null:
		return 0.0
	var accepted: float = clampf(amount, 0.0, feed_space(world, t))
	if accepted <= 0.0:
		return 0.0
	t.feed += accepted
	var sp: SpeciesDef = world.content.species(t.cohort.species) if t.cohort != null else null
	var item: String = String(sp.feed_item) if sp != null else ""
	world.events.push(EVENT_FED, id, {"map": String(t.map_id), "item": item, "amount": accepted, "hopper": t.feed})
	return accepted


## Stocks [param count] fry of [param species] into empty tank [param id]
## (validated by [StockFryCommand]). Pushes [constant EVENT_STOCKED].
func stock(world: SimWorld, id: int, species: StringName, count: int) -> void:
	var t: TankState = tank(id)
	if t == null or count <= 0:
		return
	t.cohort = Cohort.stocked(species, count, world.content.balance().livestock.size_spread)
	world.events.push(EVENT_STOCKED, id, {"map": String(t.map_id), "species": String(species), "count": count})


## Harvests tank [param id] into its output: every fish when [param min_kg] <= 0,
## otherwise only the fish weighing at least [param min_kg]. A harvested fish
## gives one [member SpeciesDef.harvest_item]; undersized fish count by weight
## (the items are [code]floor(harvested kg / market kg)[/code], at most one per
## fish). Returns the stack added to the output (null when nothing was taken).
func harvest(world: SimWorld, id: int, min_kg: float) -> ItemStack:
	var t: TankState = tank(id)
	var c: Cohort = t.cohort if t != null else null
	var sp: SpeciesDef = world.content.species(c.species) if c != null else null
	if sp == null:
		return null
	var partial: bool = min_kg > 0.0
	var n: int = c.count_at_or_above(sp, min_kg) if partial else c.count
	if n <= 0:
		return null
	var kg: float = 0.0
	for i: int in range(c.count - n, c.count):
		kg += c.weight_of(sp, i)
	var qty: int = mini(n, floori(kg / sp.market_weight_kg + 0.000001))
	var grade: int = grade_of(world, id)
	c.remove_largest(n)
	var species: StringName = c.species
	if c.count <= 0:
		t.cohort = null
	fish_harvested_total += n
	var stack: ItemStack = ItemStack.of(sp.harvest_item, qty, grade)
	t.put_output(stack)
	world.events.push(EVENT_HARVESTED, id, {"map": String(t.map_id), "species": String(species), "fish": n,
			"item": String(sp.harvest_item), "qty": qty, "grade": grade, "avg_kg": kg / float(n),
			"partial": partial})
	return stack


## Replaces [member LivestockTuning.water_change_fraction] of tank [param id]'s
## water with clean water: the connected source's, else clean sea water carried
## by hand. Pushes [constant EVENT_WATER_CHANGED].
func water_change(world: SimWorld, id: int) -> void:
	var t: TankState = tank(id)
	if t == null:
		return
	var tuning: LivestockTuning = world.content.balance().livestock
	var fresh: TankWater = t.source.duplicate_water() if t.connected else TankWater.clean_sea(tuning)
	fresh.oxygen = tuning.source_oxygen
	fresh.nutrients = 0.0
	fresh.pathogens = 0.0
	t.water.mix_in(fresh, tuning.water_change_fraction)
	world.events.push(EVENT_WATER_CHANGED, id, {"map": String(t.map_id), "fraction": tuning.water_change_fraction})


## Takes up to [param max_qty] units of [param item] (any grade, least fresh first;
## all of them when [param max_qty] < 0) from tank [param id]'s output. Returns
## the stacks taken.
func take_output(id: int, item: StringName, max_qty: int = -1) -> Array[ItemStack]:
	var t: TankState = tank(id)
	if t == null:
		return []
	return t.output.take(item, max_qty if max_qty >= 0 else 1 << 30)


## Records [param n] fish lost from [param tank] (pushes [constant EVENT_FISH_LOST];
## empties the tank when none are left). Called by [LivestockModel].
static func note_lost(world: SimWorld, t: TankState, n: int, reason: StringName) -> void:
	var c: Cohort = t.cohort
	var system: LivestockSystem = of(world)
	if system != null:
		system.fish_lost_total += n
	world.events.push(EVENT_FISH_LOST, t.id, {"map": String(t.map_id), "species": String(c.species),
			"count": n, "remaining": c.count, "reason": String(reason)})
	if c.count <= 0:
		t.cohort = null


## True when [param def_id] is a building of kind [constant CONTAINER_KIND].
static func is_container(world: SimWorld, def_id: StringName) -> bool:
	var def: BuildingDef = world.content.building(def_id)
	return def != null and def.kind == CONTAINER_KIND


## Re-reads every map's containers and water links now. Runs by itself on the
## first tick, after a load and after any structure change; tests that edit a
## grid directly can call it.
func rescan(world: SimWorld) -> void:
	var next: Dictionary[int, TankState] = {}
	for map_id: StringName in world.map_ids():
		var grid: WorldGrid = world.map(map_id)
		for s: PlacedStructure in grid.structures():
			if not is_container(world, s.def_id):
				continue
			var t: TankState = tanks.get(s.id, null)
			if t == null:
				t = _new_tank(world, map_id, s)
			t.output.map_id = map_id
			t.output.cell = s.origin
			WaterLink.refresh(world, grid, s, t)
			next[s.id] = t
	for id: int in tanks:
		if not next.has(id):
			var out: ItemBuffer = tanks[id].output
			out.closed = true
			Inventory.drop_loose(world, out.map_id, out.cell, out.take_all(), id)
		if not next.has(id) and tanks[id].is_stocked():
			var gone: TankState = tanks[id]
			var n: int = gone.cohort.count
			gone.cohort.count = 0
			note_lost(world, gone, n, &"removed")
	tanks = next
	_sort_tanks()
	_dirty = false


func _refresh_if_needed(world: SimWorld) -> void:
	if _dirty or not world.events.of_type(&"structure_placed").is_empty() \
			or not world.events.of_type(&"structure_removed").is_empty():
		rescan(world)


func _new_tank(world: SimWorld, map_id: StringName, s: PlacedStructure) -> TankState:
	var t: TankState = TankState.new()
	t.id = s.id
	t.map_id = map_id
	t.def_id = s.def_id
	t.output = ItemBuffer.create(ItemBuffer.OUTPUT, map_id, s.origin, s.id)
	t.water = TankWater.clean_sea(world.content.balance().livestock)
	return t


func _sort_tanks() -> void:
	var ids: Array[int] = []
	ids.assign(tanks.keys())
	ids.sort()
	var sorted: Dictionary[int, TankState] = {}
	for id: int in ids:
		sorted[id] = tanks[id]
	tanks = sorted
