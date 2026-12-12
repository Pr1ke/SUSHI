class_name MachineRules
extends RefCounted
## Static rules of the machines (design M1-08): which recipes a machine has the
## inputs for, whether the output has room for a whole batch, its [member
## MachineState.status] (design §2), the operate-job queries of its status
## (§2 rules 1 and 4), and the adjacent loose-crate pull (§4). [class
## MachineSystem] calls these; they never touch the system's private state.


## True when [param m]'s input holds every input of [param r].
static func has_inputs(m: MachineState, r: RecipeDef) -> bool:
	for amount: ItemAmount in r.inputs:
		if m.input.units(amount.item) < amount.qty:
			return false
	return true


## True when [param m] has an operator at work on it: the board has an
## operate-kind job ([constant Job.OPERATE] or [constant Job.COOK], see
## [method JobWork.is_operate_kind]) for [member MachineState.id] reserved by a
## member whose state is [constant StaffMember.WORKING]. A world without a
## [class StaffSystem] has no operators at all.
static func operator_working(world: SimWorld, m: MachineState) -> bool:
	var staff: StaffSystem = StaffSystem.of(world)
	if staff == null:
		return false
	for job: Job in staff.board.jobs():
		if not JobWork.is_operate_kind(job.kind) or job.reserved_by == 0 or job.target_id != m.id:
			continue
		var member: StaffMember = staff.member(job.reserved_by)
		if member != null and member.state == StaffMember.WORKING:
			return true
	return false


## True when the board has an unreserved operate-kind job for the machine itself
## ([member MachineState.id], design M1-08 §2 rule 4: the NO_STAFF status).
static func operate_job_open(world: SimWorld, m: MachineState) -> bool:
	var staff: StaffSystem = StaffSystem.of(world)
	if staff == null:
		return false
	for job: Job in staff.board.jobs():
		if JobWork.is_operate_kind(job.kind) and job.reserved_by == 0 and job.target_id == m.id:
			return true
	return false


## The status of [param m] now (design M1-08 §2, rules 1..5 in order, for both
## kinds of machine):
## 1. WORKING: an operator machine whose operate job a [constant
## [method StaffMember.WORKING]] member reserved, or a machine without an
## operator with progress_min > 0 that can run.
## 2. OUTPUT_FULL: some recipe has its inputs, but none can run.
## 3. NO_INPUT: no recipe has its inputs.
## 4. NO_STAFF: an operator machine that can run has an operate job that is not
## reserved.
## 5. IDLE: otherwise (an operator is on the way, or the job not yet posted).
static func status(world: SimWorld, system: MachineSystem, m: MachineState) -> StringName:
	var def: MachineDef = world.content.machine(m.def_id)
	if def == null:
		return MachineState.IDLE
	var wants_operator: bool = system.needs_operator(world, m)
	if wants_operator:
		# An unattended batch is under way (the operator job started it, M1-11).
		if MachineBatches.running(world, m):
			return MachineState.WORKING
		if operator_working(world, m):
			return MachineState.WORKING
	else:
		# No operator: time run up means a batch is under way, but only while
		# the machine can still run; a full output holds the machine at
		# OUTPUT_FULL until its hauls empty the output.
		if m.progress_min > 0.0 and system.can_run_now(world, m.id) == "":
			return MachineState.WORKING
	if KitchenStations.is_assembler(world, m):
		return KitchenStations.status(world, m)   # dishes to order (M1-11)
	var any_inputs: bool = false
	var any_runnable: bool = false
	for r: RecipeDef in world.content.recipes_in_group(def.recipe_group):
		if not has_inputs(m, r):
			continue
		any_inputs = true
		if system.can_run(world, m, r) == "":
			any_runnable = true
	if any_runnable:
		# Rule 4 before rule 5: an unreserved operate job means NO_STAFF; the
		# job reserved (an operator is on the way) or not yet posted is IDLE.
		if wants_operator and operate_job_open(world, m):
			return MachineState.NO_STAFF
		return MachineState.IDLE
	if any_inputs:
		return MachineState.OUTPUT_FULL
	return MachineState.NO_INPUT


## True when [param m]'s output holds room for every output of [param r] at its
## full qty (chance outputs included), after the batch: the sum of
## [method ItemBuffer.crates_for] over every item the output will hold (the
## current units plus the recipe's qty for its outputs, chance ones at full qty;
## items the recipe doesn't touch keep their units) is at most the output's
## capacity. A capacity of 0 or less is unlimited. Per-item room checks can miss
## a batch that overfills the buffer together (design M1-08 §2).
static func output_fits(world: SimWorld, m: MachineState, r: RecipeDef) -> bool:
	for amount: ItemAmount in r.outputs:
		if not m.output.allows(amount.item):
			return false
	var capacity: int = m.output.capacity
	if capacity <= 0:
		return true
	var crate_units: int = world.content.balance().crate_units
	var after: Dictionary[StringName, int] = {}   # item -> units after the batch
	for item: StringName in m.output.items():
		after[item] = m.output.units(item)
	for amount: ItemAmount in r.outputs:
		after[amount.item] = after.get(amount.item, 0) + amount.qty
	var crates: int = 0
	for item: StringName in after:
		crates += ItemBuffer.crates_for(after[item], crate_units)
	return crates <= capacity


## Pulls from the loose crates around [param m] every [member
## StaffTuning.scan_interval_ticks] ticks (design M1-08 §4): the ring of tiles
## around its rect (by row then column), every item a recipe of its group uses,
## up to the input's room. Through [method Inventory.take] and [method
## Inventory.put], so nothing is lost. Called from [method MachineSystem.tick].
static func pull_adjacent(world: SimWorld, _system: MachineSystem, m: MachineState) -> void:
	var b: BalanceDef = world.content.balance()
	var interval: int = maxi(b.staff.scan_interval_ticks, 1)
	if world.tick % interval != 0:
		return
	var def: MachineDef = world.content.machine(m.def_id)
	if def == null:
		return
	var wanted: Dictionary[StringName, bool] = {}   # item -> true, insertion-ordered
	for r: RecipeDef in world.content.recipes_in_group(def.recipe_group):
		for amount: ItemAmount in r.inputs:
			wanted[amount.item] = true
	var ring: Rect2i = Rect2(m.origin, def.size).grow(1)
	var own: Rect2i = Rect2(m.origin, def.size)
	for y: int in range(ring.position.y, ring.end.y):
		for x: int in range(ring.position.x, ring.end.x):
			var cell: Vector2i = Vector2i(x, y)
			if not ring.has_point(cell) or own.has_point(cell):
				continue
			for holder: ItemBuffer in Inventory.holders_at(world, m.map_id, cell):
				if holder.role != ItemBuffer.LOOSE or holder.closed:
					continue
				for item: StringName in wanted.keys():
					var room: int = Inventory.room(world, m.input, item)
					if room <= 0:
						break
					var stacks: Array[ItemStack] = Inventory.take(world, holder, item, room)
					for s: ItemStack in stacks:
						if Inventory.put(world, m.input, s) != s.qty:
							# No room after all: the rest goes back down (nothing is lost).
							Inventory.drop_loose(world, m.map_id, cell, [s] as Array[ItemStack], holder.owner_id)
