extends GutTest
## M1-12: the ledger, running costs, wages, interest, the credit limit and refunds.

const MAP: StringName = StorageTestSupport.MAP

var world: SimWorld
var wallet: WalletSystem


func before_each() -> void:
	world = StorageTestSupport.world()
	wallet = WalletSystem.of(world)
	wallet.ledger = Ledger.new()  # the fixture shelf and cold storage were bought already


func _run(command: SimCommand) -> String:
	return GridTestSupport.run(world, command)


func _ticks(n: int) -> void:
	StorageTestSupport.ticks(world, n)


func _start_at(day: int, hour: int, minute: int) -> void:
	world.clock.ticks = GameClock.ticks_at(day, hour, minute)


# --- ledger ---------------------------------------------------------------------------

func test_the_ledger_sums_match_the_balance() -> void:
	var start: int = wallet.coins
	_start_at(2, 8, 0)
	assert_eq(_run(PlaceStructureCommand.new(MAP, &"cold_storage", Vector2i(12, 8))), "")
	assert_eq(_run(BuyFromSupplierCommand.new(&"rice", 5)), "")
	_ticks(3 * GameClock.TICKS_PER_HOUR)
	var sum: int = 0
	for e: Dictionary in wallet.ledger.entries:
		sum += DataRead.as_int(e["amount"])
	assert_eq(wallet.coins - start, sum, "entries add up to the change")
	assert_eq(wallet.coins - start, wallet.ledger.grand_total(), "so do the totals")
	assert_eq(wallet.ledger.total(&"building"), -2500, "cold storage, filed under building")
	assert_eq(wallet.ledger.total(&"supplier"), -60)
	assert_eq(wallet.ledger.total(&"running_costs"), -60, "3 hours of two cold storages (10 an hour each)")


func test_running_costs_are_charged_every_hour() -> void:
	_start_at(2, 8, 0)
	assert_eq(_run(PlaceStructureCommand.new(MAP, &"cold_storage", Vector2i(12, 8))), "")
	assert_eq(EconomySystem.hourly_running_costs(world), 20, "two cold storages at 10; the shelf is free")
	var before: int = wallet.coins
	_ticks(GameClock.TICKS_PER_HOUR * 2)
	assert_eq(before - wallet.coins, 40, "two hours")
	assert_eq(wallet.ledger.day_total(2, &"running_costs"), -40)


# --- wages and interest ---------------------------------------------------------------

func test_wages_are_charged_at_midnight_for_the_day_that_ended() -> void:
	var payroll: FakePayrollSystem = FakePayrollSystem.new()
	payroll.wages = 150
	world.add_system(payroll)
	_start_at(3, 23, 30)
	_ticks(GameClock.TICKS_PER_HOUR)
	assert_eq(wallet.ledger.day_total(3, &"wages"), -150, "paid for day 3")
	assert_eq(wallet.ledger.day_total(4, &"wages"), 0)
	_ticks(24 * GameClock.TICKS_PER_HOUR)
	assert_eq(wallet.ledger.total(&"wages"), -300, "and again the next midnight")


func test_no_staff_means_no_wages() -> void:
	_start_at(3, 23, 30)
	_ticks(GameClock.TICKS_PER_HOUR)
	assert_eq(wallet.ledger.total(&"wages"), 0)
	assert_eq(EconomySystem.total_daily_wages(world), 0)


func test_wage_scales_with_skill() -> void:
	var b: BalanceDef = world.content.balance()
	assert_eq(b.wage_for(&"cook", 1), 80)
	assert_eq(b.wage_for(&"cook", 5), 128, "80 x 1.6")
	assert_eq(b.wage_for(&"owner", 3), 0, "the Owner draws no wage")


func test_debt_pays_daily_interest() -> void:
	wallet.coins = -1000
	_start_at(3, 23, 30)
	_ticks(GameClock.TICKS_PER_HOUR)
	assert_eq(wallet.ledger.day_total(3, &"interest"), -21, "2% of the 1,010 owed after the midnight running costs, rounded up")
	wallet.coins = 500
	_ticks(24 * GameClock.TICKS_PER_HOUR)
	assert_eq(wallet.ledger.total(&"interest"), -21, "no debt, no interest")


# --- credit limit ---------------------------------------------------------------------

func test_the_credit_limit_blocks_purchases_but_not_wages() -> void:
	var limit: int = WalletSystem.credit_limit(world)
	assert_eq(limit, 5000)
	wallet.coins = 100
	assert_eq(_run(BuyFromSupplierCommand.new(&"rice", 20)), "", "240 c: 140 of credit")
	assert_eq(wallet.coins, -140)
	wallet.coins = -limit + 10
	var reason: String = _run(BuyFromSupplierCommand.new(&"rice", 1))
	assert_string_contains(reason, "credit limit")
	assert_eq(wallet.coins, -limit + 10, "nothing was paid")
	assert_string_contains(_run(PlaceStructureCommand.new(MAP, &"storage_shelf", Vector2i(12, 12))), "credit limit")
	var payroll: FakePayrollSystem = FakePayrollSystem.new()
	payroll.wages = 400
	world.add_system(payroll)
	_start_at(3, 23, 30)
	_ticks(GameClock.TICKS_PER_HOUR)
	assert_lt(wallet.coins, -limit, "wages ignore the limit")
	assert_string_contains(WalletSystem.purchase_block(world, 1), "credit limit")


func test_credit_lets_a_purchase_go_below_zero() -> void:
	wallet.coins = 50
	assert_eq(_run(PlaceStructureCommand.new(MAP, &"storage_shelf", Vector2i(12, 12))), "", "300 c on 50 + credit")
	assert_eq(wallet.coins, -250)
	assert_string_contains(WalletSystem.purchase_block(world, 6000), "credit limit")
	wallet.coins = 100
	assert_string_contains(WalletSystem.purchase_block(world, 6000), "Not enough coins")


# --- refunds --------------------------------------------------------------------------

func test_removing_a_structure_refunds_half() -> void:
	var before: int = wallet.coins
	var cmd: PlaceStructureCommand = PlaceStructureCommand.new(MAP, &"cold_storage", Vector2i(12, 8))
	assert_eq(_run(cmd), "")
	assert_eq(wallet.coins, before - 2500)
	assert_eq(_run(RemoveStructureCommand.new(MAP, cmd.placed_id)), "")
	assert_eq(wallet.coins, before - 1250, "50% back")
	assert_eq(wallet.ledger.total(&"refund"), 1250)
	var removed: Array[SimEvent] = world.events.of_type(&"structure_removed")
	assert_eq(DataRead.as_int(removed[0].data.get("refund")), 1250)


func test_removing_a_painted_area_refunds_per_tile() -> void:
	var plot: CropPlot = CropTestSupport.paint(world, &"field_plot", Rect2i(8, 8, 3, 2))
	var def: PlaceableDef = world.content.placeable(&"field_plot")
	var s: PlacedStructure = world.map(MAP).structure(plot.id)
	assert_eq(RemoveStructureCommand.refund_for(world, s), floori(def.cost * 6 * 0.5))


# --- the daily record -----------------------------------------------------------------

func test_the_daily_record_is_bounded_and_splits_capital_from_operations() -> void:
	var l: Ledger = Ledger.new()
	l.max_days = 3
	for day: int in range(1, 7):
		l.record(day, day, &"sales", 100 * day)
		l.record(day, day, &"wages", -40)
		l.record(day, day, &"building", -1000)
	assert_eq(l.kept_days(), [4, 5, 6] as Array[int], "only the latest days")
	assert_eq(l.day_income(6), 600)
	assert_eq(l.day_costs(6), 40)
	assert_eq(l.day_profit(6), 560, "buildings are not operating costs")
	assert_eq(l.day_net(6), -440)
	assert_eq(l.total(&"sales"), 2100, "lifetime totals are kept")
	var back: Ledger = Ledger.from_dict(DataRead.as_dict(JSON.parse_string(JSON.stringify(l.to_dict()))))
	assert_eq(back.to_dict(), l.to_dict())
	l.max_entries = 5
	l.record(9, 9, &"sales", 1)
	assert_eq(l.entries.size(), 5, "recent entries are bounded too")


# --- refunds pay back only what was paid -----------------------------------------------

func test_a_starting_structure_refunds_nothing_and_a_bought_one_half() -> void:
	var fresh: SimWorld = NewGame.create_world(4)
	var pump: PlacedStructure = fresh.map(NewGame.FARM).structures_of(&"well_pump")[0]
	assert_eq(pump.paid, 0)
	var coins: int = WalletSystem.balance(fresh)
	assert_eq(GridTestSupport.run(fresh, RemoveStructureCommand.new(NewGame.FARM, pump.id)), "")
	assert_eq(WalletSystem.balance(fresh), coins, "it came free: nothing back")
	var buy: PlaceStructureCommand = PlaceStructureCommand.new(NewGame.FARM, &"well_pump", Vector2i(66, 126))
	assert_eq(GridTestSupport.run(fresh, buy), "")
	assert_eq(fresh.map(NewGame.FARM).structure(buy.placed_id).paid, 1500)
	coins = WalletSystem.balance(fresh)
	assert_eq(GridTestSupport.run(fresh, RemoveStructureCommand.new(NewGame.FARM, buy.placed_id)), "")
	assert_eq(WalletSystem.balance(fresh), coins + 750, "half of the 1,500 paid")


func test_paid_survives_a_save_and_old_saves_read_zero() -> void:
	var s: PlacedStructure = PlacedStructure.new()
	s.paid = 300
	assert_eq(PlacedStructure.from_dict(DataRead.as_dict(JSON.parse_string(JSON.stringify(s.to_dict())))).paid, 300)
	var old: Dictionary = s.to_dict()
	old.erase("paid")
	assert_eq(PlacedStructure.from_dict(old).paid, 0)
	assert_false(PlacedStructure.new().to_dict().has("paid"), "free pieces save as before")
