extends GutTest
## M1-08 (P03b): the machine side of the card's acceptance: the Owner works
## machines through Job.OPERATE, buffer limits hold with the adjacent loose
## pull, a full output stops the operator and loses nothing, and porters feed
## the machine and haul its output to storage.

const MAP: StringName = CropTestSupport.MAP
## A 2 x 1 fillet station spot, clear of the rock at (5, 2) and the road.
const SPOT: Vector2i = Vector2i(6, 4)
## Game minutes of one live tick.
const TICK_MIN: float = GameClock.TICK_MINUTES

var world: SimWorld
var staff: StaffSystem
var tuning: StaffTuning


func before_each() -> void:
	world = CropTestSupport.world()
	world.step()   # settle NewGame's starting state
	staff = StaffSystem.of(world)
	tuning = world.content.balance().staff


## Places the fillet station at [constant SPOT]; asserts it worked.
func _place_fillet() -> MachineState:
	assert_eq(GridTestSupport.run(world, PlaceStructureCommand.new(MAP, &"fillet_station", SPOT)), "")
	var m: MachineState = MachineSystem.of(world).machine_at(world, MAP, SPOT)
	assert_ne(m, null, "the fillet station registered")
	return m


## Adds the Owner at [param cell] with skill [param skill].
func _add_owner(cell: Vector2i = Vector2i(8, 8), skill: int = 5) -> StaffMember:
	return staff.add_member(world, StaffMember.OWNER, skill, "Owner", MAP, cell)


## The machine with structure id [param id], or null.
func _machine(id: int) -> MachineState:
	return MachineSystem.of(world).machine(id)


## The Owner's operate job for machine [param id], or null.
func _operate_job(id: int) -> Job:
	for j: Job in staff.board.jobs():
		if j.kind == Job.OPERATE and j.target_id == id:
			return j
	return null


## Salmon-equivalents in the world: loose salmon, the machine's salmon, and
## every 12 salmon_portion count as one fish.
func _salmon_equivalents(m: MachineState) -> int:
	var n: int = m.input.units(&"salmon") + m.output.units(&"salmon")
	n += Inventory.total_units(world, &"salmon")
	for buffer: ItemBuffer in Inventory.buffers_on(world, MAP):
		n += buffer.units(&"salmon")
	for member: StaffMember in staff.members():
		for s: ItemStack in member.carry:
			if s.item == &"salmon":
				n += s.qty
	return n + floori(Inventory.total_units(world, &"salmon_portion") / 12.0)


# --- 1: the Owner operates the fillet station --------------------------------------------

func test_the_owner_operates_the_fillet_station() -> void:
	var m: MachineState = _place_fillet()
	assert_eq(Inventory.put(world, m.input, ItemStack.of(&"salmon", 1)), 1)
	var staff_member: StaffMember = _add_owner()
	var job: Job = null
	for i: int in GameClock.ticks_from_minutes(30.0):
		world.step()
		job = _operate_job(m.id)
		if job != null:
			break
	assert_ne(job, null, "the board has an operate job for the station")
	if job == null:
		return
	assert_eq(job.role, &"processor", "the operate job needs a processor")
	var start_tick: int = -1
	var done_tick: int = -1
	var total: int = GameClock.ticks_from_minutes(60.0)
	for i: int in total:
		world.step()
		var jobs: Array[Job] = staff.board.jobs()   # read before the tick clears them
		if start_tick < 0:
			for j: Job in jobs:
				if j.kind == Job.OPERATE and j.target_id == m.id and j.reserved_by == staff_member.id \
						and staff_member.state == StaffMember.WORKING:
					start_tick = world.tick
					break
		if done_tick < 0:
			for e: SimEvent in world.events.of_type(MachineSystem.EVENT_BATCH_DONE):
				if e.entity == m.id:
					done_tick = world.tick
		if done_tick > 0:
			break
	assert_ne(m.batches, 0, "a batch ran within 60 game minutes")
	assert_eq(m.output.units(&"salmon_portion"), 12, "12 portions out")
	assert_eq(m.output.units(&"fish_scraps"), 2, "2 scraps out (the roe is a chance)")
	assert_gt(start_tick, 0, "the Owner worked the job")
	assert_gt(done_tick, 0, "the batch finished")
	if start_tick <= 0 or done_tick <= 0:
		return
	# One batch is the machine def's 10 minutes, sped up by the Owner's skill.
	var factor: float = 1.0 + tuning.skill_speed_step * maxi(staff_member.skill - 1, 0)
	var expected: float = world.content.machine(&"fillet_station").minutes / factor
	var ticks: float = GameClock.ticks_from_minutes(expected)
	assert_true(absi(done_tick - start_tick) <= maxi(1, ceili(ticks)),
			"%d ticks between working and the batch, expected about %d" % [done_tick - start_tick, ceili(ticks)])


# --- 2: no staff, no batches ---------------------------------------------------------------

func test_an_operator_machine_never_runs_without_staff() -> void:
	var m: MachineState = _place_fillet()
	assert_eq(Inventory.put(world, m.input, ItemStack.of(&"salmon", 1)), 1)
	CropTestSupport.advance(world, 120.0)
	assert_eq(m.batches, 0, "nobody works the machine")
	assert_eq(m.status, MachineState.NO_STAFF, "the machine can run and its operate job is unreserved")
	assert_eq(m.recipe_id, &"", "no batch is under way without an operator")
	assert_ne(_operate_job(m.id), null, "the producers posted the operate job")


# --- 3: the adjacent pull respects the buffer limits --------------------------------------

func test_buffer_limits_hold() -> void:
	var m: MachineState = _place_fillet()
	assert_eq(m.input.capacity, 4, "the default input_crates")
	StorageSystem.of(world).drop_loose(world, MAP, SPOT + Vector2i(1, 1),
			[ItemStack.of(&"salmon", 100)] as Array[ItemStack])
	CropTestSupport.advance(world, 5.0)
	assert_eq(Inventory.total_units(world, &"salmon"), 100, "no salmon lost")
	assert_lte(m.input.units(&"salmon"), 40, "the input holds at most 4 crates (40)")
	assert_gt(Inventory.total_units(world, &"salmon") - m.input.units(&"salmon"), 0,
			"the rest stays loose")


# --- 4: a full output stops the operator and loses nothing --------------------------------

func test_a_full_output_stops_the_operator_and_loses_nothing() -> void:
	var m: MachineState = _place_fillet()
	var crate: int = world.content.balance().crate_units
	while Inventory.put(world, m.output, ItemStack.of(&"salmon_portion", crate)) > 0:
		pass   # fill the output to its 4 crates
	assert_eq(Inventory.put(world, m.input, ItemStack.of(&"salmon", 1)), 1)
	_add_owner()
	# The Owner waits until the salmon leave the input again: the producers post
	# the operate job only when the machine can run, the Owner runs a batch (the
	# output stays full), and the job returns.
	var batched: bool = false
	for i: int in GameClock.ticks_from_minutes(30.0):
		world.step()
		if m.batches > 0:
			batched = true
			break
	assert_true(batched, "a batch ran while the output was full (the salmon left the input)")
	assert_eq(m.input.units(&"salmon"), 0, "the input is empty again")
	assert_eq(m.batches, 1, "exactly one batch")
	# After the batch the machine waits for its output to be hauled away; the
	# producers post no operate job while it is full.
	assert_true(m.status == MachineState.OUTPUT_FULL or m.status == MachineState.WORKING,
			"the machine waits for its output, got %s" % m.status)
	assert_eq(_operate_job(m.id), null, "no operate job while the output is full")
	assert_eq(_salmon_equivalents(m), 1, "no salmon lost")


# --- 5: porters feed the machine and haul the output to storage ---------------------------

func test_porters_feed_the_machine_and_haul_its_output_to_storage() -> void:
	var shelf_reason: String = GridTestSupport.run(world, PlaceStructureCommand.new(MAP, &"storage_shelf", Vector2i(12, 4)))
	assert_eq(shelf_reason, "", "the storage shelf placed")
	var m: MachineState = _place_fillet()
	assert_eq(Inventory.put(world, m.input, ItemStack.of(&"salmon", 3)), 3)
	_add_owner()
	staff.add_member(world, &"porter", 1, "Porter", MAP, Vector2i(10, 6))
	CropTestSupport.advance(world, 240.0)   # 4 game hours
	var shelf: ItemBuffer = StorageSystem.of(world).storage_at(world, MAP, Vector2i(12, 4))
	assert_ne(shelf, null)
	if shelf == null:
		return
	assert_gt(shelf.units(&"salmon_portion"), 0, "the shelf holds portions")
	assert_eq(m.batches, 3, "the station ran 3 batches")
	# 3 salmon in, every 12 portions one batch: batches + remaining salmon = 3.
	var remaining: int = m.input.units(&"salmon") + Inventory.total_units(world, &"salmon")
	assert_eq(m.batches + remaining, 3, "the salmon are conserved")


# --- 6: the rice mill ------------------------------------------------------------------------

func test_rice_mill_runs_a_batch() -> void:
	assert_eq(GridTestSupport.run(world, PlaceStructureCommand.new(MAP, &"rice_mill", SPOT)), "")
	var m: MachineState = MachineSystem.of(world).machine_at(world, MAP, SPOT)
	assert_ne(m, null, "the rice mill registered")
	assert_eq(Inventory.put(world, m.input, ItemStack.of(&"paddy_rice", 10)), 10)
	_add_owner()
	var done: bool = false
	for i: int in GameClock.ticks_from_minutes(60.0):
		world.step()
		if m.batches > 0:
			done = true
			break
	assert_true(done, "the mill ran a batch within an hour")
	assert_eq(m.output.units(&"rice"), 8, "8 rice out")
	assert_eq(m.output.units(&"rice_bran"), 2, "2 bran out")
