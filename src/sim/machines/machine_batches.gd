class_name MachineBatches
extends RefCounted
## The two ways a machine runs a batch (design M1-11 §step 1): an operator works
## on the machine ([method start] stores the batch on the machine and the
## machine then finishes it alone), or a machine without an operator runs it
## right away ([class MachineSystem].run_batch). Both share the output rule in
## [method finish_outputs], so the two paths can't drift. A batch under way keeps
## the lowest grade and freshness of the stacks it consumed.

## The machine with a batch under way: its recipe is set and its def finishes the
## batch alone (operator_minutes < minutes), i.e. an operator machine whose
## operator job started the batch.
static func running(world: SimWorld, m: MachineState) -> bool:
	var def: MachineDef = MachineSystem.of(world).def_of(world, m)
	return def != null and not m.recipe_id.is_empty() and def.operator_minutes < def.minutes


## The operator job's work on [param m] for [param r]: it takes the inputs now and
## keeps their lowest grade and freshness on the machine ([member
## MachineState.batch_grade], [member MachineState.batch_freshness]), so the
## batch it started finishes without the operator. Returns the reason the inputs
## or the output are not ready, "" on success.
static func start(world: SimWorld, m: MachineState, r: RecipeDef) -> String:
	var reason: String = MachineSystem.of(world).can_run(world, m, r)
	if not reason.is_empty():
		return reason
	var grade: int = BalanceDef.GRADES.size() - 1
	var fresh: float = 100.0
	for amount: ItemAmount in r.inputs:
		var taken: Array[ItemStack] = m.input.take(amount.item, amount.qty)
		for s: ItemStack in taken:
			grade = mini(grade, s.grade)
			fresh = minf(fresh, s.freshness)
	m.recipe_id = r.id
	var def: MachineDef = world.content.machine(m.def_id)
	m.progress_min = def.operator_minutes if def != null else 0.0
	m.batch_grade = grade
	m.batch_freshness = fresh
	return ""


## Advances the batch under way on [param m] by [param dt_min] ([param r] is its
## recipe). At [member MachineDef.minutes] the outputs go into the machine's
## output buffer and the machine resets. Returns true when a batch finished.
static func advance(world: SimWorld, m: MachineState, r: RecipeDef, dt_min: float) -> bool:
	var def: MachineDef = MachineSystem.of(world).def_of(world, m)
	if def == null or r == null:
		m.recipe_id = &""
		m.progress_min = 0.0
		return false
	m.progress_min += dt_min
	if m.progress_min < def.minutes:
		return false
	finish_outputs(world, m, r)
	return true


## Fast-forward of a machine with a batch under way ([param r] its recipe):
## finishes that one batch when the time is up (a second batch needs a new
## operator job), the rest of the time is spent.
static func advance_fast_forward(world: SimWorld, m: MachineState, r: RecipeDef, dt_min: float) -> void:
	var def: MachineDef = MachineSystem.of(world).def_of(world, m)
	if def == null or r == null:
		m.recipe_id = &""
		m.progress_min = 0.0
		return
	if m.progress_min + dt_min >= def.minutes:
		m.progress_min = def.minutes
		finish_outputs(world, m, r)
	else:
		m.progress_min += dt_min


## The recipe of the batch under way runs, or null.
static func recipe_of(world: SimWorld, m: MachineState) -> RecipeDef:
	var def: MachineDef = MachineSystem.of(world).def_of(world, m)
	if def == null:
		return null
	for r: RecipeDef in world.content.recipes_in_group(def.recipe_group):
		if r.id == m.recipe_id:
			return r
	return null


## Makes the outputs of [param r] (chance outputs through
## [method SimWorld.rng]) with the batch's grade and freshness, puts them into
## [member MachineState.output], counts the batch and pushes
## [constant MachineSystem.EVENT_BATCH_DONE], and resets the machine
## ([method MachineSystem.run_batch] and the unattended path both end here).
static func finish_outputs(world: SimWorld, m: MachineState, r: RecipeDef) -> void:
	var rng: RandomNumberGenerator = world.rng(&"machines")
	var made: Array[Dictionary] = []
	var outputs: Dictionary[StringName, int] = {}   # item -> units made (this batch)
	for amount: ItemAmount in r.outputs:
		if amount.chance < 1.0 and rng.randf() >= amount.chance:
			continue
		# The OUTPUT role only accepts what the machine itself makes: ItemBuffer
		# .add (the machine's own buffer; Inventory.put refuses OUTPUT buffers).
		var stack: ItemStack = ItemStack.of(amount.item, amount.qty, m.batch_grade, m.batch_freshness)
		m.output.add(stack)
		outputs[amount.item] = outputs.get(amount.item, 0) + amount.qty
	for item: StringName in outputs.keys():
		made.append({"item": String(item), "qty": outputs[item]})
	m.recipe_id = &""
	m.progress_min = 0.0
	m.batch_grade = BalanceDef.GRADES.size() - 1
	m.batch_freshness = 100.0
	m.batches += 1
	world.events.push(MachineSystem.EVENT_BATCH_DONE, m.id, {"map": String(m.map_id), "recipe": String(r.id), "outputs": made})
