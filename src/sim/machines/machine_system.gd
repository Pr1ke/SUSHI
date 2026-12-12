class_name MachineSystem
extends ItemHolderSystem
## The machines and kitchen stations of every map (M1-08, TECH §3.3): each
## placed machine with a [member MachineDef.recipe_group] owns an input and an
## output [ItemBuffer], runs the recipes of its group and pushes
## [constant EVENT_BATCH_DONE] and [constant EVENT_STATUS]. Machines without an
## operator advance their batch here; machines that need one are advanced by the
## operate job ([constant MachineState.WORKING], filled in by M1-08's P03b).
## Other systems reach the buffers through [Inventory] by tile.

## System id (and save key).
const ID: StringName = &"machines"
## Pushed when a machine finishes a batch (entity id; data `{"map", "recipe",
## "outputs": [{"item", "qty"}...]}`).
const EVENT_BATCH_DONE: StringName = &"machine_batch_done"
## Pushed when a machine's [member MachineState.status] changes (entity id; data
## `{"map", "status"}`).
const EVENT_STATUS: StringName = &"machine_status"

## The live machines by structure id.
var _machines: Dictionary[int, MachineState] = {}
## False until the next tick has scanned the maps (after creation or load).
var _synced: bool = false


## See [method SimWorld.system].
static func of(world: SimWorld) -> MachineSystem:
	return world.system(ID) as MachineSystem


## See [method SimSystem.system_id].
func system_id() -> StringName:
	return ID


## See [method SimSystem.order].
func order() -> int:
	return TickOrder.MACHINES


## Advances one tick: sync, structure events, then one step per machine. A
## machine with an unattended batch under way (design M1-11) advances its batch
## here, operator or not.
func tick(world: SimWorld, dt_min: float) -> void:
	_sync(world)
	_apply_structure_events(world)
	for m: MachineState in machines():
		MachineRules.pull_adjacent(world, self, m)
		if MachineBatches.running(world, m):
			MachineBatches.advance(world, m, MachineBatches.recipe_of(world, m), dt_min)
		else:
			_step(world, m, dt_min)
		_drop_compost(world, m)
		_set_status(world, m, MachineRules.status(world, self, m))


## Advances one coarse fast-forward step: machines without an operator run whole
## batches in a row (never more than live ticks would, see [_fast_forward]),
## operator machines wait for their operate job. A machine with an unattended
## batch under way finishes that batch (design M1-11).
func fast_forward(world: SimWorld, dt_min: float) -> void:
	_sync(world)
	_apply_structure_events(world)
	for m: MachineState in machines():
		if MachineBatches.running(world, m):
			MachineBatches.advance_fast_forward(world, m, MachineBatches.recipe_of(world, m), dt_min)
		elif not needs_operator(world, m) and not KitchenStations.is_assembler(world, m):
			_fast_forward(world, m, dt_min)
		_drop_compost(world, m)
		_set_status(world, m, MachineRules.status(world, self, m))


## See [method ItemHolderSystem.item_buffers]: the machine's input and output.
func item_buffers(structure_id: int) -> Array[ItemBuffer]:
	var m: MachineState = _machines.get(structure_id, null)
	return [m.input, m.output] if m != null else []


## Every buffer of every machine, sorted by structure id.
func all_item_buffers() -> Array[ItemBuffer]:
	var ids: Array[int] = _machines.keys()
	ids.sort()
	var out: Array[ItemBuffer] = []
	for id: int in ids:
		out.append_array([_machines[id].input, _machines[id].output])
	return out


## The live machines, sorted by structure id.
func machines() -> Array[MachineState]:
	var ids: Array[int] = _machines.keys()
	ids.sort()
	var out: Array[MachineState] = []
	for id: int in ids:
		out.append(_machines[id])
	return out


## The machine with structure id [param id], or null.
func machine(id: int) -> MachineState:
	return _machines.get(id, null)


## The machine covering [param cell] of [param map_id], or null. Registers the
## machines of a world no tick has run in yet, and one placed earlier this tick
## (commands run before this system), like [method StorageSystem.storage_at].
func machine_at(world: SimWorld, map_id: StringName, cell: Vector2i) -> MachineState:
	_sync(world)
	var grid: WorldGrid = world.map(map_id)
	if grid == null or not grid.in_bounds(cell.x, cell.y):
		return null
	var s: PlacedStructure = grid.structure(grid.occupant(WorldGrid.Layer.BUILDING, cell.x, cell.y))
	if s == null or not _is_machine(world, s.def_id):
		return null
	_ensure(world, map_id, s)
	return _machines[s.id]


## True when [param def_id] is a machine or station def with a recipe group.
func _is_machine(world: SimWorld, def_id: StringName) -> bool:
	var def: MachineDef = world.content.machine(def_id)
	return def != null and not def.recipe_group.is_empty()


## The machines on [param map_id], sorted by structure id.
func machines_on(map_id: StringName) -> Array[MachineState]:
	var out: Array[MachineState] = []
	for m: MachineState in machines():
		if m.map_id == map_id:
			out.append(m)
	return out


## The [MachineDef] of [param m].
func def_of(world: SimWorld, m: MachineState) -> MachineDef:
	return world.content.machine(m.def_id)


## True when [param m] needs a worker to run.
func needs_operator(world: SimWorld, m: MachineState) -> bool:
	var def: MachineDef = def_of(world, m)
	return def != null and def.needs_operator


## The recipe [param m] runs now: a station (an assembler, design M1-11 §4) makes
## the dish of [method KitchenStations.pick_dish] (its own job excluded, so the
## job doesn't hide the demand it was posted for), as an in-memory
## [class RecipeDef]; other machines the first recipe of their group whose inputs
## are all in its input buffer. Null when there is none.
func pick_recipe(world: SimWorld, m: MachineState) -> RecipeDef:
	if KitchenStations.is_assembler(world, m):
		var r: RestaurantState = KitchenStations.restaurant_of(world, m)
		var own: Job = KitchenStations.own_job(world, m)
		var dish: StringName = KitchenStations.pick_dish(world, r, m, own.id if own != null else 0)
		if dish.is_empty():
			return null
		for recipe: RecipeDef in KitchenStations.recipes_for(world, r, m):
			if recipe.id == dish:
				return recipe
		return null
	for r: RecipeDef in world.content.recipes_in_group(_recipe_group(world, m)):
		if MachineRules.has_inputs(m, r):
			return r
	return null


## The first recipe of [param m]'s group, by id (whether its inputs are there or
## not), or null. Feed hauls plan on it (design M1-08 §4).
func first_recipe(world: SimWorld, m: MachineState) -> RecipeDef:
	var group: StringName = _recipe_group(world, m)
	var recipes: Array[RecipeDef] = world.content.recipes_in_group(group)
	return recipes[0] if not recipes.is_empty() else null


## The group of recipes [param m] runs, [code]&""[/code] when its def has none.
func _recipe_group(world: SimWorld, m: MachineState) -> StringName:
	var def: MachineDef = def_of(world, m)
	return def.recipe_group if def != null else &""


## [code]""[/code] when [param r] can run on [param m]: the inputs are there and
## the output has room for every output at its full qty (chance outputs
## included). Otherwise the reason it can't.
func can_run(world: SimWorld, m: MachineState, r: RecipeDef) -> String:
	if not MachineRules.has_inputs(m, r):
		return "No input"
	if not MachineRules.output_fits(world, m, r):
		return "Output full"
	return ""


## Runs [param r] on [param m] (design M1-08 §3): takes the inputs, makes the
## outputs (chance outputs through [method SimWorld.rng]) with their lowest grade
## and freshness, puts them into [member MachineState.output] ([method can_run]
## guarantees room) and pushes [constant EVENT_BATCH_DONE]. The output part is
## shared with the unattended batch path ([method MachineBatches.finish_outputs]).
func run_batch(world: SimWorld, m: MachineState, r: RecipeDef) -> void:
	# The outputs inherit the quality of the stacks this batch CONSUMES, so the
	# grade and freshness come from what the buffer's take returns, not from what
	# is left in it (design M1-08 §2).
	var grade: int = BalanceDef.GRADES.size() - 1
	var fresh: float = 100.0
	for amount: ItemAmount in r.inputs:
		# The INPUT role only lets the machine itself take (ItemBuffer.can_take),
		# so the buffer's take does the job and returns the consumed stacks.
		for s: ItemStack in m.input.take(amount.item, amount.qty):
			grade = mini(grade, s.grade)
			fresh = minf(fresh, s.freshness)
	m.batch_grade = grade
	m.batch_freshness = fresh
	MachineBatches.finish_outputs(world, m, r)
	m.batch_grade = BalanceDef.GRADES.size() - 1
	m.batch_freshness = 100.0


## [code]""[/code] when the machine [param machine_id] can run a batch now: it
## exists and [method pick_recipe] finds a runnable recipe. Otherwise
## [code]"No machine"[/code], [code]"Busy"[/code] (an unattended batch is under
## way, design M1-11), [code]"No input"[/code] or [code]"Output full"[/code].
## A station with no dish in demand reports [code]"No input"[/code] (no recipe).
func can_run_now(world: SimWorld, machine_id: int) -> String:
	var m: MachineState = machine(machine_id)
	if m == null:
		return "No machine"
	if MachineBatches.running(world, m):
		return "Busy"
	var r: RecipeDef = pick_recipe(world, m)
	if r == null:
		return "No input"
	return can_run(world, m, r)


## Runs one batch of [param m]'s recipe (design M1-08 §3, M1-11): [method
## can_run_now] again, then [method MachineBatches.start] when the def's
## [member MachineDef.operator_minutes] are less than its [member MachineDef.minutes]
## (the operator loads the machine and it runs alone), else [method run_batch].
## [code]""[/code] on success, the reason otherwise (the job fails and the member waits).
func operate(world: SimWorld, machine_id: int) -> String:
	var reason: String = can_run_now(world, machine_id)
	if not reason.is_empty():
		return reason
	var m: MachineState = machine(machine_id)
	if KitchenStations.is_assembler(world, m):
		# The cook job makes the plate itself (design M1-11 §5, P05b step 3);
		# nothing runs here until then, and nothing is consumed.
		return "Plates come in P05b step 3"
	var r: RecipeDef = pick_recipe(world, m)
	var def: MachineDef = def_of(world, m)
	if def != null and def.operator_minutes < def.minutes:
		return MachineBatches.start(world, m, r)
	run_batch(world, m, r)
	return ""


# --- internals -------------------------------------------------------------------------


func _step(world: SimWorld, m: MachineState, dt_min: float) -> void:
	if needs_operator(world, m) or KitchenStations.is_assembler(world, m):
		return   # the operate/cook job runs the batch (P03b); stations only through their cook job (M1-11)
	var def: MachineDef = def_of(world, m)
	if def == null:
		return
	var r: RecipeDef = pick_recipe(world, m)
	if r == null:
		m.progress_min = 0.0   # nothing to run: no batch is under way
		return
	if can_run(world, m, r) != "":
		m.progress_min = 0.0   # no room: the batch waits, nothing is lost
		return
	m.progress_min += dt_min
	if m.progress_min < def.minutes:
		return
	m.recipe_id = r.id   # the batch starts; it finishes [member MachineDef.minutes] later
	run_batch(world, m, r)


## Fast-forward of a machine without an operator: as many batches in a row as
## [param dt_min] allows (design M1-08 §2), never more than live ticks give.
func _fast_forward(world: SimWorld, m: MachineState, dt_min: float) -> void:
	var def: MachineDef = def_of(world, m)
	if def == null:
		return
	var minutes: float = m.progress_min + dt_min
	while minutes >= def.minutes:
		var r: RecipeDef = pick_recipe(world, m)
		if r == null:
			minutes = 0.0   # nothing to run: no batch is under way
			break
		if can_run(world, m, r) != "":
			minutes = 0.0   # no room: the batch waits
			break
		run_batch(world, m, r)
		minutes -= def.minutes
	m.progress_min = minutes


## Pushes [constant EVENT_STATUS] when the status changed.
## Every compost (spoiled) stack of [param m]'s input and output leaves the
## machine as a loose pile at its origin (design M1-11 §8): nothing rots inside
## a machine, and the Owner hauls the pile to a waste bin.
func _drop_compost(world: SimWorld, m: MachineState) -> void:
	var spoiled_item: StringName = world.content.balance().spoiled_item
	var compost: Array[ItemStack] = []
	for buffer: ItemBuffer in [m.input, m.output]:
		for s: ItemStack in buffer.take(spoiled_item, buffer.units(spoiled_item)):
			compost.append(s)
	if not compost.is_empty():
		Inventory.drop_loose(world, m.map_id, m.origin, compost, m.id)


func _set_status(world: SimWorld, m: MachineState, status: StringName) -> void:
	if m.status == status:
		return
	m.status = status
	world.events.push(EVENT_STATUS, m.id, {"map": String(m.map_id), "status": String(status)})


## First tick after creation or load: scan every map for machines, keep loaded
## states, drop vanished structures.
func _sync(world: SimWorld) -> void:
	if _synced:
		return
	_synced = true
	var live: Dictionary[int, bool] = {}
	for map_id: StringName in world.map_ids():
		var grid: WorldGrid = world.map(map_id)
		for s: PlacedStructure in grid.structures():
			if not _is_machine(world, s.def_id):
				continue
			live[s.id] = true
			_ensure(world, map_id, s)
	for id: int in _machines.keys():
		if not live.has(id):
			_remove(world, id)


## This tick's placements and removals.
func _apply_structure_events(world: SimWorld) -> void:
	for e: SimEvent in world.events.items():
		if e.type == &"structure_removed":
			if _machines.has(e.entity):
				_remove(world, e.entity)
		elif e.type == &"structure_placed":
			var map_id: StringName = DataRead.as_string_name(e.data.get("map"))
			var grid: WorldGrid = world.map(map_id)
			var s: PlacedStructure = grid.structure(e.entity) if grid != null else null
			if s == null or not _is_machine(world, s.def_id):
				continue
			_ensure(world, map_id, s)


## Keeps a loaded machine state or creates one; refreshes map and origin.
func _ensure(world: SimWorld, map_id: StringName, s: PlacedStructure) -> void:
	var def: MachineDef = world.content.machine(s.def_id)
	var m: MachineState = _machines.get(s.id, null)
	if m == null:
		_machines[s.id] = MachineState.create(s.id, map_id, s.origin, s.def_id, def.input_crates, def.output_crates)
	else:
		m.map_id = map_id
		m.origin = s.origin


## Closes a machine's buffers and drops its items as loose crates at its origin
## (nothing is ever lost, GDD §14).
func _remove(world: SimWorld, id: int) -> void:
	var m: MachineState = _machines[id]
	_machines.erase(id)
	m.input.closed = true
	m.output.closed = true
	var all: Array[ItemStack] = m.input.take_all()
	all.append_array(m.output.take_all())
	Inventory.drop_loose(world, m.map_id, m.origin, all, id)


## See [method SimSystem.save_state].
func save_state() -> Dictionary:
	var list: Array = []
	for m: MachineState in machines():
		list.append(m.to_dict())
	return {"machines": list}


## See [method SimSystem.load_state]; accepts `{}` (old saves: the next tick
## re-scans the maps).
func load_state(data: Dictionary) -> void:
	_machines = {}
	for entry: Variant in DataRead.as_array(data.get("machines")):
		var m: MachineState = MachineState.from_dict(DataRead.as_dict(entry))
		_machines[m.id] = m
	_synced = false
