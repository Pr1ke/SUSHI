extends GutTest
## M1-06: the job producers post work on their own (feed, auto-harvest, harvest,
## water, flood, haul), staff do it, and `auto_jobs = false` stops the posts.
## Card acceptance (test 2): one hired fish handler alone keeps a tank fed for
## 3 game days without any Owner or hauler.

const MAP: StringName = CropTestSupport.MAP

var world: SimWorld
var staff: StaffSystem
var tuning: StaffTuning


func before_each() -> void:
	world = CropTestSupport.world()
	world.step()   # settle NewGame's starting state
	staff = StaffSystem.of(world)
	tuning = world.content.balance().staff


func _add(role: StringName, cell: Vector2i, map_id: StringName = MAP, skill: int = 1, who: String = "Staff") -> StaffMember:
	return staff.add_member(world, role, skill, who, map_id, cell)


func _drop_loose(cell: Vector2i, item: StringName, qty: int, map_id: StringName = MAP) -> void:
	StorageSystem.of(world).drop_loose(world, map_id, cell, [ItemStack.of(item, qty)] as Array[ItemStack])


# --- 1: a hungry tank gets fed without a click ------------------------------------------

func test_a_hungry_tank_gets_fed_without_a_click() -> void:
	world = LivestockTestSupport.world_with_tank()
	staff = StaffSystem.of(world)
	LivestockTestSupport.stock_salmon(world, LivestockTestSupport.TANK_A)
	var tank_id: int = LivestockTestSupport.tank_id_at(world, LivestockTestSupport.TANK_A)
	var tank: TankState = LivestockSystem.of(world).tank(tank_id)
	tank.feed = 0.0
	# stock_salmon's pile went into the hopper; the tank needs a fresh supply.
	_drop_loose(LivestockTestSupport.FEED_PILE, &"feed_pellet", 100, LivestockTestSupport.MAP)
	_add(StaffMember.OWNER, Vector2i(8, 8), LivestockTestSupport.MAP, 5, "Owner")
	var fed: int = 0
	for i: int in GameClock.ticks_from_minutes(60.0):
		var jobs: Array[Job] = staff.board.jobs()   # read before the tick clears the events
		world.step()
		for e: SimEvent in world.events.of_type(&"job_done"):
			for j: Job in jobs:
				if j.id == e.entity and j.kind == Job.FEED:
					fed += 1
	assert_gt(tank.feed, 0.0, "the tank has feed again")
	assert_gt(fed, 0, "a feed job ran to the end")


# --- 2: card acceptance, a fish handler alone for 3 game days ---------------------------

func test_a_hired_fish_handler_alone_keeps_a_tank_fed_for_3_days() -> void:
	world = LivestockTestSupport.world_with_tank()
	staff = StaffSystem.of(world)
	LivestockTestSupport.stock_salmon(world, LivestockTestSupport.TANK_A)
	var tank_id: int = LivestockTestSupport.tank_id_at(world, LivestockTestSupport.TANK_A)
	# 200 more pellets: enough for 3 days; nobody hauls them (no Owner).
	_drop_loose(Vector2i(10, 12), &"feed_pellet", 200, LivestockTestSupport.MAP)
	_add(&"fish_handler", Vector2i(8, 8), LivestockTestSupport.MAP)
	var ticks_seen: int = 0
	var fed_always: bool = true
	for i: int in GameClock.ticks_from_minutes(3 * 1440.0):
		ticks_seen += 1
		if ticks_seen > 250 and ticks_seen % 250 == 0:
			if not LivestockSystem.of(world).condition_report(world, tank_id).fed:
				fed_always = false
		world.step()
	assert_eq(ticks_seen, GameClock.ticks_from_minutes(3 * 1440.0), "3 game days ran")
	assert_true(fed_always, "the tank never went unfed between checks")
	var tank: TankState = LivestockSystem.of(world).tank(tank_id)
	assert_eq(tank.cohort.count, 20, "no fish were lost")


# --- 3: ready crops are harvested and hauled to storage ---------------------------------

func test_ready_crops_are_harvested_and_hauled_to_storage() -> void:
	var plot: CropPlot = CropTestSupport.paint(world, &"paddy_plot", Rect2i(8, 0, 2, 2))
	assert_eq(CropTestSupport.run(world, FloodPaddyCommand.new(MAP, Vector2i(8, 0))), "")
	assert_eq(CropTestSupport.run(world, PlantCropCommand.new(MAP, Vector2i(8, 0), &"rice")), "")
	CropTestSupport.fast_forward(world, 3 * 24 * 60.0)   # rice takes 2 days
	var counts: Dictionary = CropSystem.of(world).count_tiles(world, MAP, plot.id)
	assert_gt(DataRead.as_int(counts.get("ready")), 0, "some rice is ready")
	assert_eq(CropTestSupport.run(world, PlaceStructureCommand.new(MAP, &"storage_shelf", Vector2i(4, 4))), "")
	_add(StaffMember.OWNER, Vector2i(6, 6), MAP, 5, "Owner")
	CropTestSupport.advance(world, 120.0)
	counts = CropSystem.of(world).count_tiles(world, MAP, plot.id)
	assert_eq(DataRead.as_int(counts.get("ready")), 0, "the plot has no ready tiles left")
	var shelf: ItemBuffer = StorageSystem.of(world).storage_at(world, MAP, Vector2i(4, 4))
	assert_ne(shelf, null)
	if shelf != null:
		assert_gt(shelf.units(&"paddy_rice"), 0, "the shelf holds rice")


# --- 4: a dry field gets watered ---------------------------------------------------------

func test_a_dry_field_gets_watered() -> void:
	var plot: CropPlot = CropTestSupport.paint(world, &"field_plot", Rect2i(12, 0, 2, 2))
	assert_not_null(plot)
	if plot == null:
		return
	assert_eq(CropTestSupport.run(world, PlantCropCommand.new(MAP, Vector2i(12, 0), &"cucumber")), "")
	assert_false(plot.well_fed, "no well nearby: the field is not well fed")
	_add(StaffMember.OWNER, Vector2i(10, 4), MAP, 5, "Owner")
	CropTestSupport.advance(world, 60.0)
	var wet: bool = true
	for i: int in plot.tile_count():
		if not plot.crop[i].is_empty() and not plot.is_wet(i):
			wet = false
	assert_true(wet, "every planted tile is wet")


# --- 5: hauling loses nothing ------------------------------------------------------------

func test_haul_moves_loose_crates_into_storage_and_loses_nothing() -> void:
	assert_eq(CropTestSupport.run(world, PlaceStructureCommand.new(MAP, &"storage_shelf", Vector2i(4, 4))), "")
	_drop_loose(Vector2i(12, 12), &"rice", 25)
	_add(&"porter", Vector2i(8, 8))
	var shelf: ItemBuffer = StorageSystem.of(world).storage_at(world, MAP, Vector2i(4, 4))
	assert_ne(shelf, null)
	if shelf == null:
		return
	# Three round trips at the porter's walking speed take about an hour of game time.
	var lost: int = 0
	for i: int in 1200:
		world.step()
		if shelf.units(&"rice") >= 25:
			break
		var carried: int = 0
		for m: StaffMember in staff.members():
			for stack: ItemStack in m.carry:
				if stack.item == &"rice":
					carried += stack.qty
		if Inventory.total_units(world, &"rice") + carried != 25:
			lost += 1
	assert_eq(lost, 0, "the rice count never went missing")
	assert_eq(shelf.units(&"rice"), 25, "the shelf holds all 25 rice")


# --- 6: kitchen hauls never target the import hatch -------------------------------------

func test_kitchen_hauls_never_target_the_import_hatch() -> void:
	world = NewGame.create_world(6)
	staff = StaffSystem.of(world)
	tuning = world.content.balance().staff
	world.step()
	var hatch: PlacedStructure = world.map(NewGame.SHACK).structures_of(&"import_hatch")[0]
	var fridge: PlacedStructure = world.map(NewGame.SHACK).structures_of(&"fridge")[0]
	_drop_loose(Vector2i(6, 8), &"rice", 10, NewGame.SHACK)
	var board: JobBoard = JobBoard.new()
	var posted: int = JobProducers.scan(world, board, tuning)
	assert_gt(posted, 0, "the pile gets a haul job")
	# Only the storage hauls count here (a HAUL whose payload has no `to_role`
	# or `to_role == "store"`): the shack's kitchen stations are machines since
	# P03b, and the rice pile also feeds the rice cooker (`to_role: "input"`),
	# which is correct. The feed haul is a storage haul too, and must target the
	# rice cooker, never the hatch.
	var hauls: Array[Job] = []
	var feed: Job = null
	for j: Job in board.jobs():
		if j.kind != Job.HAUL:
			continue
		var to_role: String = DataRead.as_string(j.payload.get("to_role"))
		if to_role == "input":
			feed = j
		elif to_role != "store":
			continue
		hauls.append(j)
	assert_false(hauls.is_empty(), "the pile gets a storage haul")
	for j: Job in hauls:
		var owner_id: int = DataRead.as_int(j.payload.get("to_owner"))
		var owner_struct: PlacedStructure = world.map(NewGame.SHACK).structure(owner_id)
		var owner_def: BuildingDef = world.content.building(owner_struct.def_id) if owner_struct != null else null
		var owner_is_hatch: bool = owner_def != null and owner_def.kind == &"import_hatch"
		assert_false(owner_is_hatch, "a storage haul never targets the import hatch (target %d)" % owner_id)
	# The rice pile feeds the rice cooker: the feed haul exists and targets it.
	var cooker: PlacedStructure = world.map(NewGame.SHACK).structures_of(&"rice_cooker")[0]
	assert_not_null(feed, "the rice pile gets a feed haul into the rice cooker")
	if feed != null:
		assert_eq(DataRead.as_int(feed.payload.get("to_owner")), cooker.id,
				"the feed haul targets the rice cooker, not the hatch (hatch id %d)" % hatch.id)
	# Fill the fridge: no storage haul is posted for the pile any more (the feed
	# haul into the machine is not one).
	var fridge_buffer: ItemBuffer = null
	for b: ItemBuffer in Inventory.buffers_on(world, NewGame.SHACK):
		if b.owner_id == fridge.id:
			fridge_buffer = b
	assert_not_null(fridge_buffer)
	if fridge_buffer != null:
		var capacity: int = fridge_buffer.capacity
		while Inventory.room(world, fridge_buffer, &"rice") > 0:
			var moved: int = Inventory.put(world, fridge_buffer, ItemStack.of(&"rice", capacity))
			if moved <= 0:
				break
		var full_board: JobBoard = JobBoard.new()
		JobProducers.scan(world, full_board, tuning)
		var full_hauls: int = 0
		for j: Job in full_board.jobs():
			if j.kind != Job.HAUL:
				continue
			var to_role: String = DataRead.as_string(j.payload.get("to_role"))
			if to_role == "input":
				continue
			full_hauls += 1
		assert_eq(full_hauls, 0, "a full fridge gets no storage haul")


# --- 7: a haul that can't reach its drop puts the crate down ------------------------------

## Total rice in the world: loose piles plus whatever every member carries.
func _rice_held() -> int:
	var total: int = Inventory.total_units(world, &"rice")
	for m: StaffMember in staff.members():
		for stack: ItemStack in m.carry:
			if stack.item == &"rice":
				total += stack.qty
	return total


## The walkable tiles around the shelf at `cell` that are not already blocked.
func _open_tiles_around(cell: Vector2i) -> Array[Vector2i]:
	var grid: PathGrid = staff.planner.grid(world, MAP)
	var tiles: Array[Vector2i] = []
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var tile: Vector2i = cell + Vector2i(dx, dy)
			if grid != null and grid.is_walkable(tile):
				tiles.append(tile)
	return tiles


func test_a_haul_whose_drop_becomes_unreachable_drops_the_crate() -> void:
	assert_eq(CropTestSupport.run(world, PlaceStructureCommand.new(MAP, &"storage_shelf", Vector2i(4, 4))), "")
	_drop_loose(Vector2i(12, 12), &"rice", 10)
	var porter: StaffMember = _add(&"porter", Vector2i(8, 8))
	# Wait until the porter is on leg 1 of the haul, carrying the crate, and has
	# started walking to the shelf.
	var walking: bool = false
	for i: int in 600:
		world.step()
		if porter.leg == 1 and not porter.carry.is_empty() and porter.state == StaffMember.WALKING:
			walking = true
			break
	assert_true(walking, "the porter walks leg 1 with the crate within 600 ticks")
	# Wall in the shelf: every walkable tile next to it becomes blocked, so the
	# leg-1 goals are gone and the job turns unreachable.
	var walled: int = 0
	for tile: Vector2i in _open_tiles_around(Vector2i(4, 4)):
		if CropTestSupport.run(world, PlaceStructureCommand.new(MAP, &"storage_shelf", tile)).is_empty():
			walled += 1
	assert_gt(walled, 0, "the shelf's surroundings are blocked")
	# 200 more ticks: nothing may be lost on the way to the drop.
	for i: int in 200:
		world.step()
		assert_eq(_rice_held(), 10, "all 10 rice still exist on tick %d" % i)
	assert_true(porter.carry.is_empty(), "the porter carries nothing at the end")
	assert_eq(Inventory.total_units(world, &"rice"), 10, "the rice sits in the world as loose piles")


# --- 8: auto_jobs off posts nothing ------------------------------------------------------

func test_auto_jobs_off_posts_nothing() -> void:
	world = LivestockTestSupport.world_with_tank()
	staff = StaffSystem.of(world)
	staff.auto_jobs = false
	LivestockTestSupport.stock_salmon(world, LivestockTestSupport.TANK_A)
	var tank: TankState = LivestockSystem.of(world).tank(LivestockTestSupport.tank_id_at(world, LivestockTestSupport.TANK_A))
	tank.feed = 0.0
	_add(StaffMember.OWNER, Vector2i(8, 8), LivestockTestSupport.MAP, 5, "Owner")
	CropTestSupport.advance(world, 60.0)
	assert_eq(staff.board.size(), 0, "the board stays empty")
	assert_eq(tank.feed, 0.0, "and nothing feeds the tank")
