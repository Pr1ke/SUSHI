class_name JobWork
extends RefCounted
## Maps a [class Job] to the instant command that does its effect (M1-06), and
## to the work and goals a staff member needs. The instant commands stay the
## source of truth for scenarios, tests and the Owner's click
## ([class QueueOwnerJobCommand] validates through [method check]). Haul jobs
## (M1-06 step 1) are two legs: pick the items up ([method finish] leg 0), then
## drop them into a storage buffer (leg 1).

## [method finish] returns this instead of a reason when a haul job's pickup
## leg is done and the drop leg is next: [class StaffSystem] then sends the
## member to the leg-1 goals, still holding the job.
const CONTINUE: String = "continue"

## The haul payload keys (M1-06): the item, the source buffer's role, the
## target tile and the target structure's owner id (0 for no structure).
const PAYLOAD_ITEM: String = "item"
const PAYLOAD_ROLE: String = "role"
const PAYLOAD_TO: String = "to"
const PAYLOAD_TO_OWNER: String = "to_owner"
## The feed haul's destination role (M1-08): "store" for a storage haul,
## "input" for a machine's input buffer.
const PAYLOAD_TO_ROLE: String = "to_role"


## True when [param kind] is a job that works a machine: [constant Job.OPERATE]
## (an operator machine) or [constant Job.COOK] (a kitchen station, M1-11). Both
## go through [method MachineSystem.operate] and the operator-minute work time.
static func is_operate_kind(kind: StringName) -> bool:
	return kind == Job.OPERATE or kind == Job.COOK


## The instant command that does [param job]'s effect, or null for kinds without
## one (haul, and the M1-08/M1-11 kinds).
static func command_for(job: Job) -> SimCommand:
	match job.kind:
		Job.FEED:
			return FeedTankCommand.new(job.map_id, job.target_id)
		Job.HARVEST_TANK:
			return HarvestTankCommand.new(job.map_id, job.target_id, DataRead.as_float(job.payload.get("min_kg"), 0.0))
		Job.PLANT:
			return PlantCropCommand.new(job.map_id, job.cell, DataRead.as_string_name(job.payload.get("crop")))
		Job.HARVEST_PLOT:
			return HarvestPlotCommand.new(job.map_id, job.cell)
		Job.WATER:
			return WaterPlotCommand.new(job.map_id, job.cell)
		Job.FLOOD:
			return FloodPaddyCommand.new(job.map_id, job.cell)
	return null


## Why the job can't be done now ("" when it can): the instant command's
## validate(), or "Nothing to do for <kind>" when [method command_for] is null
## and the kind is not haul.
static func check(world: SimWorld, job: Job) -> String:
	if job.kind == Job.HAUL:
		return ""
	if JobWork.is_operate_kind(job.kind):
		var machines: MachineSystem = MachineSystem.of(world)
		return machines.can_run_now(world, job.target_id) if machines != null else "No machine"
	var command: SimCommand = command_for(job)
	if command == null:
		return "Nothing to do for %s" % String(job.kind)
	return command.validate(world)


## Where to stand for [param job], leg [param leg]: around its target structure
## (the walkable tiles next to its rect, [method PathGrid.work_tiles]) when
## [member Job.target_id] names a structure on [member Job.map_id]; else the
## job cell itself when it is walkable; else the walkable tiles around the job
## cell. A haul on leg 1 stands by its target structure (`to_owner`), or by the
## `to` tile when that structure is gone. Empty when there is nowhere to stand.
static func goals(world: SimWorld, job: Job, grid: PathGrid, from: Vector2i, leg: int = 0) -> Array[Vector2i]:
	if grid == null:
		return [] as Array[Vector2i]
	if job.kind == Job.HAUL and leg == 1:
		var target: PlacedStructure = world.map(job.map_id).structure(DataRead.as_int(job.payload.get(PAYLOAD_TO_OWNER), 0))
		if target != null:
			return grid.work_tiles(target.rect(), from)
		var to_cell: Vector2i = _to_cell(job)
		if grid.is_walkable(to_cell):
			return [to_cell]
		var around_to: Array[Vector2i] = grid.work_tiles(Rect2i(to_cell, Vector2i.ONE), from)
		return around_to
	if job.target_id != 0:
		var structure: PlacedStructure = world.map(job.map_id).structure(job.target_id)
		if structure != null:
			var around: Array[Vector2i] = grid.work_tiles(structure.rect(), from)
			if not around.is_empty():
				return around
	if grid.is_walkable(job.cell):
		return [job.cell]
	var around_cell: Array[Vector2i] = grid.work_tiles(Rect2i(job.cell, Vector2i.ONE), from)
	if not around_cell.is_empty():
		return around_cell
	return [] as Array[Vector2i]


## The base work time of [param job] in game minutes:
## [member StaffTuning.work_minutes] for its kind, 1.0 when the kind has none.
## plant and harvest_plot scale with the tiles they work on (the tuning value
## is per tile); haul uses the tuning value per leg; operate and cook take the
## machine def's [member MachineDef.operator_minutes] when it has them (the
## operator's time at the machine, design M1-11), else its [member MachineDef.minutes].
static func work_minutes(world: SimWorld, job: Job, tuning: StaffTuning) -> float:
	match job.kind:
		Job.OPERATE, Job.COOK:
			# The operator's time at the machine (design M1-11): operator_minutes
			# when the def has them (the rice cooker: 2 of 40), else the batch time.
			var machines: MachineSystem = MachineSystem.of(world)
			var m: MachineState = machines.machine(job.target_id) if machines != null else null
			if m == null:
				return tuning.work_minutes.get(job.kind, 1.0)
			var def: MachineDef = machines.def_of(world, m)
			if def != null and def.operator_minutes < def.minutes:
				return def.operator_minutes
			return def.minutes if def != null else tuning.work_minutes.get(job.kind, 1.0)
		Job.PLANT:
			var plot: CropPlot = CropSystem.of(world).plot_at(world, job.map_id, job.cell)
			if plot == null:
				return tuning.work_minutes.get(job.kind, 1.0)
			var counts: Dictionary = CropSystem.of(world).count_tiles(world, job.map_id, plot.id)
			return tuning.work_minutes.get(job.kind, 1.0) * DataRead.as_float(counts.get("empty"))
		Job.HARVEST_PLOT:
			var crop_plot: CropPlot = CropSystem.of(world).plot_at(world, job.map_id, job.cell)
			if crop_plot == null:
				return tuning.work_minutes.get(job.kind, 1.0)
			var crop_counts: Dictionary = CropSystem.of(world).count_tiles(world, job.map_id, crop_plot.id)
			return tuning.work_minutes.get(job.kind, 1.0) * maxi(DataRead.as_int(crop_counts.get("ready")), 1)
	return tuning.work_minutes.get(job.kind, 1.0)


## Does [param job]'s effect now. Returns "" on success, [constant CONTINUE]
## when a haul's pickup is done and the drop is next, or the reason it failed:
## the instant command's validate() and then apply(), or for haul:
## "Nothing left to carry" (leg 0, nothing in the source) and
## "No room at the target" (leg 1; the leftovers become a loose pile at the
## member's tile, nothing is lost).
static func finish(world: SimWorld, job: Job, m: StaffMember) -> String:
	if job.kind == Job.HAUL:
		return _haul(world, job, m)
	if JobWork.is_operate_kind(job.kind):
		var machines: MachineSystem = MachineSystem.of(world)
		return machines.operate(world, job.target_id) if machines != null else "No machine"
	var command: SimCommand = command_for(job)
	if command == null:
		return "Nothing to do for %s" % String(job.kind)
	var reason: String = command.validate(world)
	if not reason.is_empty():
		return reason
	command.apply(world)
	return ""


# --- haul -----------------------------------------------------------------------------

## Leg 0: take up to one crate of the source buffer's first item into the
## member's carry (CONTINUE). Leg 1: put every carried stack into the target
## buffer; what does not fit goes back down as loose crates (nothing is lost).
static func _haul(world: SimWorld, job: Job, m: StaffMember) -> String:
	var item: StringName = DataRead.as_string_name(job.payload.get(PAYLOAD_ITEM, &""))
	var role: StringName = DataRead.as_string_name(job.payload.get(PAYLOAD_ROLE, &""))
	if m.leg == 0:
		var source: ItemBuffer = _buffer_at(world, job.map_id, job.cell, role, job.target_id)
		if source == null or item.is_empty():
			return "Nothing left to carry"
		var b: BalanceDef = world.content.balance()
		var taken: Array[ItemStack] = Inventory.take(world, source, item, b.crate_units)
		if taken.is_empty():
			return "Nothing left to carry"
		m.carry.append_array(taken)   # append: a carried crate from an earlier leg is never overwritten
		return CONTINUE
	var leftovers: Array[ItemStack] = []
	var target: ItemBuffer = null
	if DataRead.as_int(job.payload.get(PAYLOAD_TO_OWNER), 0) != 0:
		# Feed hauls (M1-08) drop into the machine's input (`to_role`); storage
		# hauls into its STORE buffer.
		var to_role: StringName = DataRead.as_string_name(job.payload.get(PAYLOAD_TO_ROLE, String(ItemBuffer.STORE)))
		target = _target_buffer(world, job.map_id, DataRead.as_int(job.payload.get(PAYLOAD_TO_OWNER), 0), to_role)
	for stack: ItemStack in m.carry:
		if target != null:
			Inventory.put(world, target, stack)
		if not stack.is_empty():
			leftovers.append(stack)
	m.carry = [] as Array[ItemStack]
	if not leftovers.is_empty():
		Inventory.drop_loose(world, m.map_id, m.cell(), leftovers, m.id)
		return "No room at the target"
	return ""


## The open buffer on [param map_id] at [param cell] with [param role] and
## [param owner_id], or null (closed buffers and wrong roles don't count).
static func _buffer_at(world: SimWorld, map_id: StringName, cell: Vector2i, role: StringName, owner_id: int) -> ItemBuffer:
	var storage: StorageSystem = StorageSystem.of(world)
	if role == ItemBuffer.LOOSE and storage != null:
		var pile: ItemBuffer = storage.loose_at(map_id, cell)
		if pile != null and not pile.closed:
			return pile
	if owner_id == 0:
		return null
	for buffer: ItemBuffer in Inventory.buffers_on(world, map_id):
		if buffer.cell == cell and buffer.role == role and buffer.owner_id == owner_id and not buffer.closed:
			return buffer
	return null


## The open buffer of [param role] owned by [param owner_id] on [param map_id]
## (the haul target: a storage STORE buffer, or a machine's INPUT buffer for a
## feed haul), or null when it is gone or closed.
static func _target_buffer(world: SimWorld, map_id: StringName, owner_id: int, role: StringName) -> ItemBuffer:
	for buffer: ItemBuffer in Inventory.buffers_on(world, map_id):
		if buffer.role == role and buffer.owner_id == owner_id and not buffer.closed:
			return buffer
	return null


## The haul's `to` tile from its payload.
static func _to_cell(job: Job) -> Vector2i:
	var to: Array = DataRead.as_array(job.payload.get(PAYLOAD_TO, []))
	return Vector2i(DataRead.as_int(to[0], 0) if to.size() > 0 else 0,
			DataRead.as_int(to[1], 0) if to.size() > 1 else 0)
