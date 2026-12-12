extends GutTest
## M1-12: the supplier. Orders are paid at once, the van arrives after the lead
## time, goods go to the hatch or farm storage, and nothing is lost when full.

const FARM: StringName = NewGame.FARM
const SHELF: Vector2i = Vector2i(62, 120)

var world: SimWorld
var supplier: SupplierSystem


func before_each() -> void:
	world = NewGame.create_world(5)
	supplier = SupplierSystem.of(world)
	# Most tests want a farm with nowhere to unload but what they build.
	assert_eq(_run(RemoveStructureCommand.new(FARM, _crate_id())), "")


func _crate_id() -> int:
	var found: Array[PlacedStructure] = world.map(FARM).structures_of(&"supply_crate")
	return found[0].id if not found.is_empty() else -1


func _run(command: SimCommand) -> String:
	return GridTestSupport.run(world, command)


func _ticks(n: int) -> void:
	for i: int in n:
		world.step()


func _shelf() -> ItemBuffer:
	assert_eq(_run(PlaceStructureCommand.new(FARM, &"storage_shelf", SHELF)), "")
	return StorageSystem.of(world).storage_at(world, FARM, SHELF)


func _events(type: StringName) -> Array[SimEvent]:
	return world.events.of_type(type)


## Fills the shack's import hatch stock to capacity (M1-17 added the hatch to the
## starting structures), so that hatch deliveries have to fall back to the farm
## storage — the path these tests are about. The filler gets grade 3 and fresh-
## ness 100 so the dock (which moves grade-0 rice, C) prefers the delivery.
func _fill_hatch() -> void:
	var h: HatchState = DockSystem.of(world).hatch_on(NewGame.SHACK)
	assert_not_null(h, "the shack starts with an import hatch")
	var crate_units: int = world.content.balance().crate_units
	var filler: ItemStack = ItemStack.of(&"rice", h.stock.capacity * crate_units, 3)
	filler.freshness = 100.0
	h.stock.add(filler)
	assert_eq(h.stock.units(&"rice"), h.stock.capacity * crate_units, "the hatch stock is full")


func test_the_van_arrives_after_exactly_the_lead_time() -> void:
	_fill_hatch()   # M1-17: rice goes to the hatch, not the farm shelf
	var hh: HatchState = DockSystem.of(world).hatch_on(NewGame.SHACK)
	var coins: int = WalletSystem.balance(world)
	var order_tick: int = world.clock.ticks
	assert_eq(_run(BuyFromSupplierCommand.new(&"rice", 20)), "")
	assert_eq(WalletSystem.balance(world), coins - 240, "paid at once (12 each)")
	var dispatched: Array[SimEvent] = _events(SupplierSystem.EVENT_DISPATCHED)
	assert_eq(dispatched.size(), 1)
	var lead: int = GameClock.ticks_from_minutes(30.0)
	assert_eq(lead, 250)
	var arrive: int = DataRead.as_int(dispatched[0].data.get("arrive_tick"))
	assert_eq(arrive - order_tick, lead)
	var seen: int = -1
	for i: int in 400:
		world.step()
		var orders: Array[SupplierOrder] = supplier.orders()
		var odesc: Array = []
		for o: SupplierOrder in orders:
			odesc.append(String(o.item) + " rem" + str(o.remaining) + " " + String(o.state) + " arr" + str(o.arrive_tick))
		var dbgs: Array = []
		var dsys: DockSystem = DockSystem.of(world)
		for d: DockState in dsys.docks():
			var parts: Array = []
			for s: ItemStack in dsys.hatch_on(d.link).stock.stacks:
				parts.append("g%d q%d" % [s.grade, s.qty])
			dbgs.append("dock" + str(d.id) + " link" + String(d.link) + " sent" + str(d.sent))
			for t: ItemStack in d.inbox.stacks:
				dbgs.append("inbox g%d q%d" % [t.grade, t.qty])
		var hdbg: Array = []
		for s: ItemStack in DockSystem.of(world).hatch_on(NewGame.SHACK).stock.stacks:
			hdbg.append("g%d q%d" % [s.grade, s.qty])
		assert_true(_events(SupplierSystem.EVENT_DELIVERED).is_empty(),
				"DIAG t=%d arrive=%d orders=%s hstock=%s %s" % [world.clock.ticks, arrive, odesc, hdbg, dbgs])
		if not _events(SupplierSystem.EVENT_DELIVERED).is_empty():
			seen = world.clock.ticks
			break
	assert_eq(seen, arrive, "unloaded on the arrival tick, not before (hstock now %d)" % hh.stock.units(&"rice"))
	assert_gt(hh.stock.units(&"rice"), 0, "the rice went to the shack's import hatch (M1-17)")
	assert_eq(supplier.pending_units(), 0)
	assert_eq(supplier.delivered(&"rice"), 20)
	assert_eq(world.entities.count_of_kind(SupplierSystem.KIND), 0, "the order is gone")


func test_feed_goes_to_farm_storage_and_ingredients_fall_back_to_it_without_a_hatch() -> void:
	var shelf: ItemBuffer = _shelf()
	assert_eq(world.content.supplier_offer(&"feed_pellet").destination, &"farm")
	assert_eq(world.content.supplier_offer(&"rice").destination, &"hatch")
	assert_eq(_run(BuyFromSupplierCommand.new(&"feed_pellet", 30)), "")
	assert_eq(_run(BuyFromSupplierCommand.new(&"rice", 10)), "")
	_ticks(260)
	assert_eq(shelf.units(&"feed_pellet"), 30)
	var h: HatchState = DockSystem.of(world).hatch_on(NewGame.SHACK)
	assert_eq(h.stock.units(&"rice"), 10, "M1-17: the rice lands in the hatch stock, not the shelf")
	assert_eq(shelf.units(&"rice"), 0)


func test_a_full_farm_keeps_the_order_pending_and_raises_blocked_events() -> void:
	_fill_hatch()   # the hatch is full, so the rice can only go to the farm
	assert_eq(_run(BuyFromSupplierCommand.new(&"rice", 10)), "")
	_ticks(260)
	assert_eq(supplier.pending_units(&"rice"), 10, "no storage: the van waits at the gate")
	assert_eq(supplier.orders()[0].state, SupplierOrder.WAITING)
	assert_eq(supplier.delivered(), 0)
	var blocked: int = 0
	var start: int = world.clock.ticks
	for i: int in GameClock.TICKS_PER_HOUR * 2:
		world.step()
		blocked += _events(SupplierSystem.EVENT_BLOCKED).size()
	assert_between(blocked, 2, 3, "reported about once an hour, not every tick")
	assert_gt(world.clock.ticks, start)
	var shelf: ItemBuffer = _shelf()
	_ticks(2)
	assert_eq(shelf.units(&"rice"), 10, "unloaded as soon as there is room; nothing was lost")
	assert_eq(supplier.pending_units(), 0)


func test_a_partial_unload_keeps_the_rest_on_the_van() -> void:
	_fill_hatch()   # the hatch is full, so the rice can only go to the farm
	var shelf: ItemBuffer = _shelf()
	assert_eq(shelf.capacity, 6)
	assert_eq(_run(BuyFromSupplierCommand.new(&"rice", 80)), "")
	_ticks(260)
	assert_eq(shelf.units(&"rice"), 60, "6 crates of 10")
	assert_eq(supplier.pending_units(&"rice"), 20)
	assert_eq(_run(PlaceStructureCommand.new(FARM, &"storage_shelf", SHELF + Vector2i(0, 3))), "")
	_ticks(2)
	assert_eq(supplier.pending_units(), 0)
	assert_eq(supplier.delivered(&"rice"), 80)


func test_order_validation() -> void:
	assert_string_contains(BuyFromSupplierCommand.new(&"salmon", 1).validate(world), "doesn't sell")
	assert_string_contains(BuyFromSupplierCommand.new(&"rice", 0).validate(world), "1 to 200")
	assert_string_contains(BuyFromSupplierCommand.new(&"rice", 201).validate(world), "1 to 200")
	assert_eq(BuyFromSupplierCommand.new(&"rice", 200).validate(world), "")
	var coins: int = WalletSystem.balance(world)
	assert_eq(_run(BuyFromSupplierCommand.new(&"salmon_portion", 1000)), "An order holds 1 to 200 units")
	assert_eq(WalletSystem.balance(world), coins)


func test_ledger_files_orders_under_supplier() -> void:
	assert_eq(_run(BuyFromSupplierCommand.new(&"sugar", 10)), "")
	assert_eq(WalletSystem.of(world).ledger.total(&"supplier"), -40)
	var changed: Array[SimEvent] = _events(WalletSystem.EVENT_COINS_CHANGED)
	assert_eq(DataRead.as_string(changed[0].data.get("category")), "supplier")


func test_a_stand_in_hatch_takes_ingredients_before_the_farm_does() -> void:
	# The import hatch isn't in content yet (M1-17). A shelf standing in for it,
	# named by the balance data, must be picked first for hatch deliveries.
	var shelf: ItemBuffer = _shelf()
	var other: ItemBuffer = StorageSystem.of(world).storage_at(world, FARM, SHELF)
	assert_same(other, shelf)
	world.content.balance().import_hatch_def = &"storage_shelf"
	assert_eq(_run(PlaceStructureCommand.new(FARM, &"storage_shelf", SHELF + Vector2i(0, 3))), "")
	var hatch: ItemBuffer = StorageSystem.of(world).storage_at(world, FARM, SHELF + Vector2i(0, 3))
	var targets: Array[ItemBuffer] = SupplyTarget.buffers(world, &"hatch", &"rice")
	assert_eq(targets.size(), 2, "the stand-in, then the farm storage (the same two shelves, deduplicated)")
	assert_true(targets.has(hatch))


func test_the_new_game_has_a_free_supply_crate_that_takes_farm_deliveries_first() -> void:
	var fresh: SimWorld = NewGame.create_world(5)
	var found: Array[PlacedStructure] = fresh.map(FARM).structures_of(&"supply_crate")
	assert_eq(found.size(), 1, "one crate by the farm gate")
	assert_eq(found[0].paid, 0, "it came free")
	var shelf_cmd: PlaceStructureCommand = PlaceStructureCommand.new(FARM, &"storage_shelf", SHELF)
	assert_eq(GridTestSupport.run(fresh, shelf_cmd), "")
	assert_eq(GridTestSupport.run(fresh, BuyFromSupplierCommand.new(&"feed_pellet", 30)), "")
	for i: int in 260:
		fresh.step()
	var st: StorageSystem = StorageSystem.of(fresh)
	assert_eq(st.storage_at(fresh, FARM, found[0].origin).units(&"feed_pellet"), 30, "the crate first")
	assert_eq(st.storage_at(fresh, FARM, SHELF).units(&"feed_pellet"), 0)
	assert_eq(GridTestSupport.run(fresh, BuyFromSupplierCommand.new(&"feed_pellet", 70)), "")
	for i: int in 260:
		fresh.step()
	assert_eq(st.storage_at(fresh, FARM, found[0].origin).units(&"feed_pellet"), 80, "8 crates, then the rest")
	assert_eq(st.storage_at(fresh, FARM, SHELF).units(&"feed_pellet"), 20, "spills onto the shelf")
