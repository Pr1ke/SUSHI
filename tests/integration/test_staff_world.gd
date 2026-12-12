extends GutTest
## M1-06 acceptance sweep: the whole staff system on the real farm. The busy day
## is deterministic, save and load mid-walk / mid-work / carrying stays in step,
## nothing is lost on a busy farm, and the staff counts stay sane under load.

## A game day in ticks (1440 minutes at 0.12 minutes per tick).
const DAY_TICKS: int = 12000

## The farm supply crate (a storage shelf by the gate): haul jobs deliver here.
const CRATE: Vector2i = Vector2i(60, 130)

## The staff entrance by the farm gate.
const GATE: Vector2i = Vector2i(60, 131)

var world: SimWorld
var staff: StaffSystem


func before_each() -> void:
	world = _staff_scenario_world(21)
	staff = StaffSystem.of(world)


## The `staff` scenario's setup on a fresh [param seed]: sea intake, 10 salmon,
## 80 loose pellets, candidates 0-2 hired, the starting field planted with shiso
## and one clicked harvest job for it. The world is busy on every front (walk,
## work, carry). The Owner's auto jobs post jobs of their own, which is fine:
## both worlds in these tests run the same commands and the same ticks.
func _staff_scenario_world(w_seed: int) -> SimWorld:
	var w: SimWorld = NewGame.create_world(w_seed)
	var grid: WorldGrid = w.map(NewGame.FARM)
	var field: PlacedStructure = grid.structures_of(&"field_plot")[0]
	var cell: Vector2i = field.origin
	assert_eq(GridTestSupport.run(w, PlantCropCommand.new(NewGame.FARM, cell, &"shiso")), "",
			"the field is planted")
	for command: SimCommand in [
			PlaceStructureCommand.new(NewGame.FARM, &"sea_intake", Vector2i(35, 117), 0),
			DebugSpawnItemsCommand.new(NewGame.FARM, Vector2i(46, 117), &"feed_pellet", 80),
			HireStaffCommand.new(0),
			HireStaffCommand.new(1),
			HireStaffCommand.new(2)]:
		assert_eq(GridTestSupport.run(w, command), "")
	var tank: PlacedStructure = w.map(NewGame.FARM).structures_of(&"round_tank")[0]
	var stock: StockFryCommand = StockFryCommand.new(NewGame.FARM, tank.id, &"salmon", 10)
	assert_eq(GridTestSupport.run(w, stock), "")
	# Make the tank hungry (like the producer test does), so the scan posts its feed
	# job and the team is busy on the first tick and the whole day stays busy.
	var tank_state: TankState = LivestockSystem.of(w).tank(tank.id)
	tank_state.feed = 0.0
	return w


## The [member StaffMember] states that mean mid-walk, mid-work or carrying.
func _busy_states() -> Array[StringName]:
	return [StaffMember.WALKING, StaffMember.WORKING, StaffMember.TRANSFER]


## True when a member of [param w] is mid-walk, mid-work, in transfer or carrying.
func _busy_in(w: SimWorld) -> bool:
	for m: StaffMember in StaffSystem.of(w).members():
		if _busy_states().has(m.state) or not m.carry.is_empty():
			return true
	return false


## --- 1: the busy day is deterministic ------------------------------------------------------

func test_a_busy_day_is_deterministic() -> void:
	var other: SimWorld = _staff_scenario_world(21)
	for i: int in DAY_TICKS:
		world.step()
		other.step()
	assert_eq(world.state_hash(), other.state_hash(), "same seed, same commands, same day")


# --- 2: save and load at awkward moments stays in step ----------------------------------------

func test_save_and_load_at_awkward_moments_stays_in_step() -> void:
	var moments: Array[int] = [37, 250, 1111, 4000]
	for moment: int in moments:
		var original: SimWorld = _staff_scenario_world(21)
		var copy: SimWorld = _staff_scenario_world(21)
		for i: int in moment:
			original.step()
			copy.step()
		if moment == 250:
			for i: int in 2000:
				if _busy_in(copy):
					break
				original.step()
				copy.step()
			assert_true(_busy_in(copy), "someone is mid-walk, mid-work or carrying at the save")
		var doc: SaveDocument = SaveDocument.from_world(copy)
		assert_true(doc.is_ok(), doc.error)
		var loaded: SimWorld = SaveDocument.from_json(doc.to_json()).to_world()
		assert_eq(loaded.state_hash(), original.state_hash(), "equal right after the round trip")
		for i: int in 6000 - moment:
			original.step()
			loaded.step()
		assert_eq(loaded.state_hash(), original.state_hash(),
				"both worlds stay equal from tick %d to 6000" % moment)


# --- 3: nothing is lost on a busy farm ---------------------------------------------------------

func test_nothing_is_lost_on_a_busy_farm() -> void:
	var last: int = Inventory.total_units(world, &"shiso")
	for i: int in DAY_TICKS:
		world.step()
		if (i + 1) % 250 != 0:
			continue
		var now: int = Inventory.total_units(world, &"shiso")
		assert_true(now >= last, "the shiso stock never falls (tick %d)" % world.tick)
		last = now


# --- 4: the staff counts stay sane under load --------------------------------------------------

func test_staff_counts_stay_sane_under_load() -> void:
	assert_true(GridTestSupport.run(world, HireStaffCommand.new(0)).length() > 0,
			"candidate 0 is already on the team")
	for index: int in [3, 4, 5]:
		assert_eq(GridTestSupport.run(world, HireStaffCommand.new(index)), "", "candidate %d hires" % index)
	var grid: WorldGrid = world.map(NewGame.FARM)
	var piles: Array[Vector2i] = []
	for plot_x: int in [0, 1, 2]:
		for plot_y: int in [3, 4]:
			var rect: Rect2i = grid.plot_rect(Vector2i(plot_x, plot_y))
			piles.append(Vector2i(rect.position.x + 4, rect.position.y + 4))
			piles.append(Vector2i(rect.position.x + 20, rect.position.y + 4))
			piles.append(Vector2i(rect.position.x + 4, rect.position.y + 20))
			piles.append(Vector2i(rect.position.x + 20, rect.position.y + 20))
	var posted: int = 0
	for cell: Vector2i in piles:
		var stacks: Array[ItemStack] = [ItemStack.of(&"rice", 10)] as Array[ItemStack]
		StorageSystem.of(world).drop_loose(world, NewGame.FARM, cell, stacks)
		var payload: Dictionary = {"item": "rice", "role": "loose", "to": [CRATE.x, CRATE.y]}
		var id: int = staff.board.post(Job.make(Job.HAUL, NewGame.FARM, 0, cell,
				world.content.balance().staff, false, payload), world.tick)
		assert_gt(id, 0, "a haul job went on the board at %s" % str(cell))
		posted += 1
	assert_eq(posted, 24, "24 haul jobs of 10 rice each are on the board")
	var added: int = 0
	for index: int in 24:
		staff.add_member(world, &"porter", 2, "Porter %d" % index, NewGame.FARM, GATE)
		added += 1
	assert_eq(added, 24, "24 porters stand at the gate")
	assert_eq(staff.members().size(), 31, "Owner + 6 candidates + 24 porters")
	var resolved: Dictionary[int, String] = {}
	for i: int in 2000:
		world.step()
		assert_true(staff.planner.served_last_tick <= 20, "the path cap holds (tick %d)" % world.tick)
		var by_member: Dictionary[int, int] = {}
		for job: Job in staff.board.jobs():
			if job.reserved_by == 0:
				continue
			assert_false(by_member.has(job.reserved_by), "a member holds two jobs on tick %d" % world.tick)
			by_member[job.reserved_by] = job.id
		for e: SimEvent in world.events.of_type(&"job_done"):
			resolved[e.entity] = "done"
		for e: SimEvent in world.events.of_type(&"job_failed"):
			resolved[e.entity] = "failed"
		for e: SimEvent in world.events.of_type(&"job_unreachable"):
			resolved[e.entity] = "unreachable"
	for job_id: int in resolved:
		assert_null(staff.board.job(job_id), "resolved job %d left the board" % job_id)
	var unresolved: int = 0
	for job: Job in staff.board.jobs():
		if not resolved.has(job.id):
			unresolved += 1
	assert_eq(unresolved, 0, "every job is done, failed or unreachable")
	assert_eq(Inventory.total_units(world, &"rice"), 240, "all 240 rice still exist")
