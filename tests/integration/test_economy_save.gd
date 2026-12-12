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
	# M1-17: hatch items (rice, sugar) land in the shack's import hatch first. Fill
	# its stock so they fall back to the farm shelf, as this scenario expects.
	var hatch: HatchState = DockSystem.of(w).hatch_on(NewGame.SHACK)
	var crate_units: int = w.content.balance().crate_units
	hatch.stock.add(ItemStack.of(&"rice", hatch.stock.capacity * crate_units))
	GridTestSupport.run(w, PlaceStructureCommand.new(FARM, &"storage_shelf", Vector2i(62, 120)))
	GridTestSupport.run(w, BuyFromSupplierCommand.new(&"rice", 30))
	GridTestSupport.run(w, BuyFromSupplierCommand.new(&"feed_pellet", 30))
	_advance(w, GameClock.TICKS_PER_HOUR * 3)
	GridTestSupport.run(w, BuyFromSupplierCommand.new(&"sugar", 5))
	assert_eq(SupplierSystem.of(w).orders().size(), 1, "a van is still on the road")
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
	assert_eq(SupplierSystem.of(loaded).pending_units(), 5, "the sugar had no crate free on the full shelf (and the hatch was full), and still waits")
	assert_lt(WalletSystem.of(w).ledger.total(&"wages"), 0, "wages were paid on the way")


func test_the_same_commands_give_the_same_hash() -> void:
	var hashes: Array[int] = []
	for i: int in 2:
		var w: SimWorld = _world()
		GridTestSupport.run(w, BuyFromSupplierCommand.new(&"rice", 7))
		_advance(w, 2000)
		hashes.append(w.state_hash())
	assert_eq(hashes[0], hashes[1])
