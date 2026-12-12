extends GutTest
## M1-12 acceptance: the ledger and pending supplier orders survive save and
## load, and a loaded world stays in step with the original (state hash).

const FARM: StringName = NewGame.FARM


func _world() -> SimWorld:
	var w: SimWorld = NewGame.create_world(11)
	var crate: PlacedStructure = w.map(FARM).structures_of(&"supply_crate")[0]
	GridTestSupport.run(w, RemoveStructureCommand.new(FARM, crate.id))  # so the sugar has to wait on a full shelf
	var payroll: FakePayrollSystem = FakePayrollSystem.new()
	payroll.wages = 120
	w.add_system(payroll)
	return w


func _reload(w: SimWorld) -> SimWorld:
	var doc: SaveDocument = SaveDocument.from_json(SaveDocument.from_world(w).to_json())
	assert_true(doc.is_ok(), doc.error)
	var loaded: SimWorld = doc.to_world()
	var payroll: FakePayrollSystem = FakePayrollSystem.new()
	payroll.wages = 120
	loaded.add_system(payroll)
	return loaded


func _advance(w: SimWorld, ticks: int) -> void:
	for i: int in ticks:
		w.step()


func test_pending_orders_and_the_ledger_round_trip() -> void:
	var w: SimWorld = _world()
	# The sugar (hatch) and rice (hatch) go to the shack's import hatch; the
	# feed pellets (farm) can't land: the supply crate was removed in _world.
	GridTestSupport.run(w, BuyFromSupplierCommand.new(&"sugar", 5))
	GridTestSupport.run(w, BuyFromSupplierCommand.new(&"rice", 30))
	_advance(w, GameClock.TICKS_PER_HOUR * 2)
	var hatch: HatchState = DockSystem.of(w).hatch_on(NewGame.SHACK)
	assert_gt(hatch.stock.units(&"rice"), 0, "the rice went to the shack's import hatch (M1-17)")
	assert_eq(SupplierSystem.of(w).orders().size(), 0, "both hatch vans delivered")
	# Now the hatch stock is full (M1-17): a new order can't land and waits.
	var hatch2: HatchState = DockSystem.of(w).hatch_on(NewGame.SHACK)
	var crate_units: int = w.content.balance().crate_units
	var stock_full: bool = false
	for i: int in 100:
		hatch2.stock.add(ItemStack.of(&"sugar", 10, 3))
		var spare: int = 0
		for s: ItemStack in hatch2.stock.stacks:
			if s.grade == 3:
				spare += s.qty
		if spare >= (hatch2.stock.capacity - 1) * crate_units:
			stock_full = true
			break
	assert_true(stock_full, "the hatch stock is full of sugar (M1-17)")
	GridTestSupport.run(w, BuyFromSupplierCommand.new(&"sugar", 15))
	assert_eq(SupplierSystem.of(w).orders().size(), 1, "a van is on the road")
	assert_gt(WalletSystem.of(w).ledger.entries.size(), 3)
	var loaded: SimWorld = _reload(w)
	assert_eq(loaded.state_hash(), w.state_hash())
	var a: SupplierOrder = SupplierSystem.of(w).orders()[0]
	var b: SupplierOrder = SupplierSystem.of(loaded).orders()[0]
	assert_eq(b.to_dict(), a.to_dict(), "the pending order is intact")
	assert_eq(WalletSystem.of(loaded).ledger.to_dict(), WalletSystem.of(w).ledger.to_dict())
	assert_eq(WalletSystem.of(loaded).coins, WalletSystem.of(w).coins)
	_advance(w, 30 * GameClock.TICKS_PER_HOUR)
	_advance(loaded, 30 * GameClock.TICKS_PER_HOUR)
	assert_eq(loaded.state_hash(), w.state_hash(), "still in step after a day and a half")
	assert_eq(SupplierSystem.of(loaded).pending_units(), 15, "the hatch stock was full (M1-17), so the sugar still waits")
	assert_lt(WalletSystem.of(w).ledger.total(&"wages"), 0, "wages were paid on the way")


func test_the_same_commands_give_the_same_hash() -> void:
	var hashes: Array[int] = []
	for i: int in 2:
		var w: SimWorld = _world()
		GridTestSupport.run(w, BuyFromSupplierCommand.new(&"rice", 7))
		_advance(w, 2000)
		hashes.append(w.state_hash())
	assert_eq(hashes[0], hashes[1])
