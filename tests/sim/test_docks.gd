extends GutTest
## M1-17: the export dock and the import hatch — the crate transfer, its rate,
## its backup behaviour, the returns, and the supplier's hatch delivery.

var world: SimWorld


func before_each() -> void:
	world = NewGame.create_world(5)
	world.step()   # the first tick syncs the docks and hatches


## The starting export dock's state (the only one in a new world).
func _dock() -> DockState:
	return DockSystem.of(world).docks()[0]


## The starting import hatch of the shack.
func _hatch() -> HatchState:
	return DockSystem.of(world).hatch_on(NewGame.SHACK)


## Runs [param n] ticks.
func _ticks(n: int) -> void:
	for i: int in n:
		world.step()


func test_new_game_has_a_dock_linked_to_the_shack_and_a_hatch() -> void:
	var ds: DockSystem = DockSystem.of(world)
	assert_not_null(ds, "a new game has a DockSystem")
	_ticks(1)   # the first tick syncs the maps
	var grid: WorldGrid = world.map(NewGame.FARM)
	var docks_on_farm: int = 0
	var found_id: int = -1
	for s: PlacedStructure in grid.structures():
		if s.def_id == &"export_dock":
			docks_on_farm += 1
			found_id = s.id
	assert_eq(docks_on_farm, 1, "the farm starts with one export dock")
	assert_eq(ds.docks().size(), 1, "the dock is registered")
	var d: DockState = _dock()
	assert_eq(d.id, found_id, "the state carries the structure id")
	assert_eq(d.link, NewGame.SHACK, "the dock is linked to the shack")
	assert_eq(d.inbox.role, ItemBuffer.INPUT, "the inbox takes only")
	assert_eq(d.return_bay.role, ItemBuffer.OUTPUT, "the return bay is an output")
	assert_eq(d.inbox.capacity, world.content.building(&"export_dock").capacity, "inbox capacity from data")
	var h: HatchState = _hatch()
	assert_not_null(h, "the shack starts with an import hatch")
	assert_eq(h.stock.role, ItemBuffer.STORE, "the stock is a store")
	assert_eq(h.stock.capacity, world.content.building(&"import_hatch").capacity, "hatch capacity from data")


func test_throughput_matches_data_within_one_percent() -> void:
	_dock().inbox.add(ItemStack.of(&"rice", 100000))
	var sent_events: int = 0
	var crates_sent: int = 0
	for i: int in 500:
		world.step()
		for e: SimEvent in world.events.of_type(DockSystem.EVENT_CRATE_SENT):
			sent_events += 1
			crates_sent += DataRead.as_int(e.data.get("qty"))
		_hatch().stock.take_all()
	var expected: int = DataRead.as_int(round(world.content.building(&"export_dock").throughput_per_min * 500.0 * GameClock.TICK_MINUTES))
	assert_eq(expected, 240, "the data gives 240 crates in 500 ticks")
	assert_eq(sent_events, expected, "one crate_sent event per crate (got %d)" % sent_events)
	assert_eq(crates_sent, expected * world.content.balance().crate_units, "and each carried a full crate")
	assert_true(absi(sent_events - expected) <= DataRead.as_int(ceil(float(expected) * 0.01)), "within one percent")


func test_full_hatch_backs_up_and_loses_nothing() -> void:
	var d: DockState = _dock()
	var h: HatchState = _hatch()
	d.inbox.add(ItemStack.of(&"rice", 5000))
	var before: int = 5000   # nothing else holds items at the start
	_ticks(600)   # far more than the stock holds
	var after: int = d.inbox.units() + h.stock.units() + h.returns.units() + d.return_bay.units()
	assert_eq(after, before, "a full hatch backs the crates up, none is lost")
	assert_gt(h.stock.crates_used(world.content.balance().crate_units), 0, "the hatch holds crates")
	assert_true(h.stock.crates_used(world.content.balance().crate_units) <= h.stock.capacity, "within capacity")


func test_idle_dock_does_not_bank_a_burst() -> void:
	var d: DockState = _dock()
	_ticks(100)   # idle for 12 game minutes
	assert_lte(d.acc, 1.0, "an idle dock never banks more than one crate")
	d.inbox.add(ItemStack.of(&"rice", 100))
	_ticks(1)
	assert_lte(DockSystem.of(world).sent_total(), 1, "it then sends at most the one crate it may hold")


func test_returns_reach_the_farm_return_bay() -> void:
	var d: DockState = _dock()
	var h: HatchState = _hatch()
	h.returns.add(ItemStack.of(&"rice_vinegar", 100))
	_ticks(20)
	assert_gt(d.return_bay.units(&"rice_vinegar"), 0, "returns reach the dock's return bay")
	assert_lt(h.returns.units(), 100, "the hatch's returns drain")
	assert_gt(DockSystem.of(world).returned_total(), 0, "the counter moves")
	assert_eq(d.return_bay.role, ItemBuffer.OUTPUT, "the bay is an output (take only)")
	assert_eq(d.inbox.can_take(), false, "the inbox stays put-only")


func test_transfer_keeps_grade_and_freshness() -> void:
	var d: DockState = _dock()
	d.inbox.add(ItemStack.of(&"salmon_portion", 50, 3, 60.0))
	_ticks(10)
	var h: HatchState = _hatch()
	assert_gt(h.stock.units(&"salmon_portion"), 0, "the crate arrived")
	for s: ItemStack in h.stock.stacks:
		assert_eq(s.item, &"salmon_portion")
		assert_eq(s.grade, 3, "the grade carries over")
		assert_gt(s.freshness, 55.0, "the freshness carries over (cold decay only)")
		assert_lt(s.freshness, 60.0, "and it did decay in the cold stock")


func test_supplier_delivers_hatch_items_into_the_hatch_stock_never_returns() -> void:
	assert_eq(_run(BuyFromSupplierCommand.new(&"rice", 40)), "", "the order is accepted")
	_ticks(350)   # lead time is 30 game minutes
	var h: HatchState = _hatch()
	assert_eq(h.stock.units(&"rice"), 40, "the van unloaded into the hatch stock")
	assert_eq(h.returns.units(), 0, "the returns buffer stays empty (hidden from the supplier)")
	assert_eq(_dock().return_bay.units(&"rice"), 0, "nothing came back")
	assert_eq(SupplierSystem.of(world).delivered(&"rice"), 40, "the supplier counts the delivery")
	# The dock sends what the stock holds; the rice never comes back as a return.
	_ticks(300)
	assert_eq(_dock().return_bay.units(), 0, "the hatch stock never turns into returns")
	assert_eq(DockSystem.of(world).returned_total(), 0, "no return events either")


func test_removing_the_dock_drops_its_crates_as_loose() -> void:
	var d: DockState = _dock()
	d.inbox.add(ItemStack.of(&"rice", 100))
	_ticks(2)
	var dock_id: int = _place_dock()   # a second, unlinked dock
	assert_ne(dock_id, -1, "found free farmland for a second dock")
	_dock2(dock_id).inbox.add(ItemStack.of(&"rice", 100))
	_ticks(1)
	assert_eq(_run(RemoveStructureCommand.new(NewGame.FARM, dock_id)), "", "the new dock is removed")
	_ticks(1)
	assert_null(DockSystem.of(world).dock(dock_id), "the dock state is gone")
	assert_eq(Inventory.total_units(world, &"rice"), 200, "both docks' crates lie loose on the farm")


## A new world with one export dock and its hatch in a plain interior map
## ("kitchen", linked to the dock), no other structures: the hatch can be
## removed there, unlike the shack's fixed one (test_docks).
func _dock_hatch_world() -> SimWorld:
	var w: SimWorld = NewGame.create_world(11)
	var farm: WorldGrid = w.map(NewGame.FARM)
	for s: PlacedStructure in farm.structures():
		if s.def_id != &"supply_crate":
			farm.remove_structure(s.id)
	var kitchen: WorldGrid = WorldGrid.new(&"kitchen", Vector2i(8, 8), WorldGrid.KIND_INTERIOR, 4)
	for y: int in 8:
		for x: int in 8:
			kitchen.set_terrain(x, y, WorldGrid.Terrain.FLOOR)
	w.add_map(kitchen)
	var dock_id: int = -1
	for s: PlacedStructure in farm.structures():
		if s.def_id == &"export_dock":
			dock_id = s.id
			s.interior_map_id = &"kitchen"
	assert_ne(dock_id, -1, "the farm keeps its export dock")
	w.step()   # sync: the dock links to the kitchen, the hatch registers there
	return w


## Places a second export dock on free farmland and returns its id (-1 on failure).
func _place_dock() -> int:
	WalletSystem.of(world).coins = 100000   # the starting wallet may not cover it
	for y: int in range(120, 145):
		for x: int in range(90, 115):
			var cmd: PlaceStructureCommand = PlaceStructureCommand.new(NewGame.FARM, &"export_dock", Vector2i(x, y))
			if _run(cmd).is_empty() and cmd.placed_id != EntityStore.NONE:
				return cmd.placed_id
	return -1


## The state of the dock with [param id].
func _dock2(id: int) -> DockState:
	return DockSystem.of(world).dock(id)


func test_fast_forward_moves_no_more_than_live() -> void:
	var d: DockState = _dock()
	d.inbox.add(ItemStack.of(&"rice", 100000))
	var moved: int = 0
	world.fast_forward_step(30.0)
	for e: SimEvent in world.events.of_type(DockSystem.EVENT_CRATE_SENT):
		moved += 1
	assert_true(moved <= 120, "30 game minutes at 4/min is at most 120 crates (got %d)" % moved)
	assert_gt(moved, 0, "and it moved crates")
	assert_eq(d.return_bay.units(), 0, "no phantom returns")


func test_events_report_the_units_actually_moved() -> void:
	# A stack smaller than one crate: the events must carry the 3 units that
	# really moved, not the planned crate size.
	_dock().inbox.add(ItemStack.of(&"rice", 3))
	var sent_qty: int = -1
	var arrived_qty: int = -1
	for i: int in 10:
		world.step()
		for e: SimEvent in world.events.of_type(DockSystem.EVENT_CRATE_SENT):
			sent_qty = DataRead.as_int(e.data.get("qty"))
		for e: SimEvent in world.events.of_type(DockSystem.EVENT_CRATE_ARRIVED):
			arrived_qty = DataRead.as_int(e.data.get("qty"))
	assert_eq(sent_qty, 3, "the crate_sent event reports the 3 units that moved")
	assert_eq(arrived_qty, 3, "the crate_arrived event reports the 3 units that moved")
	assert_eq(_hatch().stock.units(&"rice"), 3, "and the hatch holds exactly those units")


func test_items_spawned_at_the_dock_before_the_first_tick_go_into_its_inbox() -> void:
	var raw: SimWorld = NewGame.create_world(5)   # no step() yet: the docks are not registered
	assert_eq(GridTestSupport.run(raw, DebugSpawnItemsCommand.new(NewGame.FARM, Vector2i(85, 151), &"rice", 200)), "")
	var docks: DockSystem = DockSystem.of(raw)
	var dock_state: DockState = null
	for d: DockState in docks.docks():
		dock_state = d
	assert_not_null(dock_state, "the dock registered when the command asked for it")
	assert_eq(dock_state.inbox.units(&"rice"), 200, "the inbox holds the spawned rice")
	var loose: ItemBuffer = StorageSystem.of(raw).loose_at(NewGame.FARM, Vector2i(85, 151))
	assert_true(loose == null or loose.units() == 0, "nothing landed as a loose pile at the dock")
	raw.step()
	assert_true(dock_state.inbox.units(&"rice") <= 200, "the dock still holds the same buffer after a tick")
	var total: int = dock_state.inbox.units() + dock_state.return_bay.units()
	var h: HatchState = docks.hatch_on(NewGame.SHACK)
	total += h.stock.units() + h.returns.units()
	assert_eq(total, 200, "after one tick the units are all still in the dock and hatch")


func _run(command: SimCommand) -> String:
	return GridTestSupport.run(world, command)
