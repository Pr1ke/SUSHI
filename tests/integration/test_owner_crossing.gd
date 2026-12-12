extends GutTest
## M1-06 acceptance (card): the Owner crosses between the farm and the shack for
## a clicked job on the other map, comes home when there is nothing left to do,
## ordinary staff never cross, and a save during a transfer reloads deterministically.

## The farm tile under the shack's door ([member BuildingDef.entry] of the facade).
const FARM_DOOR: Vector2i = Vector2i(82, 155)
## The shack's staff entrance ([member MapDef.staff_entrance]).
const SHACK_ENTRANCE: Vector2i = Vector2i(12, 10)
## The hidden TRANSFER time in ticks: 2 game minutes per crossing ([member StaffTuning.map_transfer_minutes]).
const TRANSFER_TICKS: int = 17


func _owner(world: SimWorld) -> StaffMember:
	return StaffSystem.of(world).owner()


## The rice loose beside the shack fridge and the owner_only haul job to it.
## The source tile is the first walkable tile next to the fridge: leg 0 stands on
## the job cell, and the fridge tile itself is solid.
func _post_shack_haul(world: SimWorld) -> void:
	var tuning: StaffTuning = world.content.balance().staff
	var fridge: PlacedStructure = world.map(NewGame.SHACK).structures_of(&"fridge")[0]
	var grid: PathGrid = PathGrid.build(world, NewGame.SHACK)
	var source: Vector2i = Vector2i(-1, -1)
	for neighbour: Vector2i in [fridge.origin + Vector2i.RIGHT, fridge.origin + Vector2i.LEFT,
			fridge.origin + Vector2i.DOWN, fridge.origin + Vector2i.UP]:
		if grid.is_walkable(neighbour):
			source = neighbour
			break
	assert_ne(source.x, -1, "a walkable tile stands next to the fridge")
	var stacks: Array[ItemStack] = [ItemStack.of(&"rice", 10, 1)]
	StorageSystem.of(world).drop_loose(world, NewGame.SHACK, source, stacks)
	var payload: Dictionary = {
		"item": "rice", "role": "loose",
		"to_owner": fridge.id, "to": [fridge.origin.x, fridge.origin.y],
	}
	StaffSystem.of(world).board.post(Job.make(Job.HAUL, NewGame.SHACK, 0, source, tuning, true, payload),
			world.tick)


func test_the_owner_crosses_to_the_shack_for_a_clicked_job_and_comes_back() -> void:
	var world: SimWorld = NewGame.create_world(8)
	world.step()
	StaffSystem.of(world).auto_jobs = false   # M1-06: this test is about the crossing, not the Owner's chores
	_post_shack_haul(world)
	var o: StaffMember = _owner(world)
	assert_eq(o.map_id, NewGame.FARM)
	assert_eq(o.home_map, NewGame.FARM)
	var staff: StaffSystem = StaffSystem.of(world)
	var saw_door: bool = false
	var transfer_ticks: int = 0
	var seen_left: int = 0
	var seen_arrived: int = 0
	var saw_shack: bool = false
	var job_done: bool = false
	var ticks: int = 0
	for i: int in 3 * GameClock.TICKS_PER_HOUR:
		world.step()
		ticks += 1
		for e: SimEvent in world.events.of_type(&"staff_left_map"):
			if e.entity == o.id:
				seen_left += 1
		for e: SimEvent in world.events.of_type(&"staff_arrived_map"):
			if e.entity == o.id:
				seen_arrived += 1
		for e: SimEvent in world.events.of_type(&"job_done"):
			job_done = true
		if o.state == StaffMember.TRANSFER:
			transfer_ticks += 1
		elif o.cell() == FARM_DOOR:
			saw_door = true
		elif o.map_id == NewGame.SHACK:
			saw_shack = true
		if saw_shack and o.map_id == NewGame.FARM and o.state == StaffMember.IDLE:
			break   # the whole trip is done
	assert_true(saw_door, "the Owner walked to the farm door tile (82, 155)")
	assert_true(absi(transfer_ticks - 2 * TRANSFER_TICKS) <= 1,
			"hidden in TRANSFER for 2 game minutes each way")
	assert_true(saw_shack, "the Owner appeared on the shack")
	assert_true(job_done, "the haul finished (job_done)")
	assert_eq(Inventory.count_at(world, NewGame.SHACK, Vector2i(1, 1), &"rice"), 10, "the rice is in the fridge")
	assert_eq(seen_left, 2, "staff_left_map once out, once back")
	assert_eq(seen_arrived, 2, "staff_arrived_map once in, once back")
	assert_eq(o.map_id, NewGame.FARM, "the Owner came home")
	assert_eq(o.state, StaffMember.IDLE, "and went idle")
	assert_true(o.cell().distance_to(FARM_DOOR) <= 1.5, "back at the farm door, near (82, 155)")
	assert_lt(ticks, 3 * GameClock.TICKS_PER_HOUR, "the whole crossing fits in 3 game hours")


func test_staff_never_cross_maps() -> void:
	var world: SimWorld = NewGame.create_world(8)
	world.step()
	StaffSystem.of(world).auto_jobs = false   # M1-06: this test is about the crossing, not the Owner's chores
	var porter: StaffMember = StaffSystem.of(world).add_member(world, &"porter", 2, "Porter",
			NewGame.FARM, Vector2i(60, 131))
	assert_eq(porter.home_map, NewGame.FARM)
	var tuning: StaffTuning = world.content.balance().staff
	var job_id: int = StaffSystem.of(world).board.post(
			Job.make(Job.HAUL, NewGame.SHACK, 0, Vector2i(2, 8), tuning, false,
					{"item": "rice", "role": "loose", "to": [62, 135]}), world.tick)
	assert_gt(job_id, 0, "the job is on the board")
	for i: int in 600:
		world.step()
		assert_eq(porter.map_id, NewGame.FARM, "the porter stays on the farm")
	var job: Job = StaffSystem.of(world).board.job(job_id)
	assert_not_null(job, "the job is still open")
	assert_eq(job.reserved_by, 0, "the porter never took it")


func test_save_during_transfer() -> void:
	var world: SimWorld = NewGame.create_world(8)
	world.step()
	StaffSystem.of(world).auto_jobs = false   # M1-06: this test is about the crossing, not the Owner's chores
	_post_shack_haul(world)
	var o: StaffMember = _owner(world)
	var in_transfer: bool = false
	for i: int in 3 * GameClock.TICKS_PER_HOUR:
		world.step()
		if o.state == StaffMember.TRANSFER:
			in_transfer = true
			break
	assert_true(in_transfer, "the Owner is mid-transfer")
	var doc: SaveDocument = SaveDocument.from_world(world)
	assert_true(doc.is_ok(), doc.error)
	var loaded: SimWorld = SaveDocument.from_json(doc.to_json()).to_world()
	assert_eq(loaded.state_hash(), world.state_hash(), "equal right after loading")
	var lo: StaffMember = StaffSystem.of(loaded).owner()
	assert_eq(lo.state, StaffMember.TRANSFER, "the transfer survives the save")
	for i: int in 30:
		world.step()
		loaded.step()
	assert_eq(_owner(world).map_id, NewGame.SHACK, "the Owner is on the shack in the first world")
	assert_eq(StaffSystem.of(loaded).owner().map_id, NewGame.SHACK, "the Owner is on the shack in both")
	for i: int in 270:
		world.step()
		loaded.step()
	assert_eq(loaded.state_hash(), world.state_hash(), "both worlds stay equal after the transfer")
