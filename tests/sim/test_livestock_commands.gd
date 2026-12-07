extends GutTest
## M1-01: the livestock commands (StockFry, FeedTank, HarvestTank, WaterChange),
## partial harvest by size, the harvest output buffer, the events and the
## placeholder water link (WaterLink).

const MAP: StringName = LivestockTestSupport.MAP

var world: SimWorld
var ls: LivestockSystem
var tank_id: int
var salmon: SpeciesDef


func before_each() -> void:
	world = LivestockTestSupport.world_with_tank()
	ls = LivestockSystem.of(world)
	tank_id = LivestockTestSupport.tank_id_at(world, LivestockTestSupport.TANK_A)
	salmon = world.content.species(&"salmon")


func _run(cmd: SimCommand) -> String:
	return GridTestSupport.run(world, cmd)


func _events(type: StringName) -> Array[SimEvent]:
	return world.events.of_type(type)


# --- StockFry ------------------------------------------------------------------------

func test_stock_fry_pays_the_fry_cost_and_pushes_stocked() -> void:
	assert_eq(_run(StockFryCommand.new(MAP, tank_id, &"salmon", 20)), "")
	assert_eq(WalletSystem.balance(world), LivestockTestSupport.COINS - 7000 - 20 * 60, "tank, intake, 20 fry at 60")
	assert_eq(ls.tank(tank_id).fish_count(), 20)
	assert_eq(_events(LivestockSystem.EVENT_STOCKED).size(), 1)
	assert_eq(DataRead.as_int(_events(LivestockSystem.EVENT_STOCKED)[0].data.get("count")), 20)


func test_stock_fry_rejections() -> void:
	assert_eq(_run(StockFryCommand.new(MAP, tank_id, &"salmon", 21)), "Stock 1 to 20 Salmon in this tank",
			"capacity 20 per round tank (CONTENT 2)")
	assert_eq(_run(StockFryCommand.new(MAP, tank_id, &"salmon", 0)), "Stock 1 to 20 Salmon in this tank")
	assert_eq(_run(StockFryCommand.new(MAP, tank_id, &"tuna", 5)), "Unknown species \"tuna\"")
	var intake: int = world.map(MAP).occupant(WorldGrid.Layer.BUILDING, 1, 4)
	assert_eq(_run(StockFryCommand.new(MAP, intake, &"salmon", 5)), "Sea intake is not a tank")
	assert_eq(_run(StockFryCommand.new(MAP, 9999, &"salmon", 5)), "There is no tank there")
	assert_eq(_run(StockFryCommand.new(&"nowhere", tank_id, &"salmon", 5)), "Unknown map \"nowhere\"")
	assert_eq(_run(StockFryCommand.new(MAP, tank_id, &"salmon", 10)), "")
	assert_eq(_run(StockFryCommand.new(MAP, tank_id, &"salmon", 5)), "The tank already holds fish: harvest it first")
	WalletSystem.of(world).coins = 100 - WalletSystem.credit_limit(world)
	ls.harvest(world, tank_id, 0.0)
	assert_eq(_run(StockFryCommand.new(MAP, tank_id, &"salmon", 5)), "The Co-op's credit limit stops this purchase (needs 300, you can borrow 100 more)")


func test_a_tank_can_be_named_by_a_tile_of_its_footprint() -> void:
	var cmd: StockFryCommand = StockFryCommand.new(MAP, EntityStore.NONE, &"salmon", 3)
	cmd.at = LivestockTestSupport.TANK_A + Vector2i(2, 2)
	assert_eq(_run(cmd), "")
	assert_eq(ls.tank(tank_id).fish_count(), 3)
	var miss: WaterChangeCommand = WaterChangeCommand.new(MAP)
	miss.at = Vector2i(12, 12)
	assert_eq(_run(miss), "There is no tank there")


func test_validate_has_no_side_effects_before_the_first_scan() -> void:
	var fresh: SimWorld = NewGame.create_world(3)
	var tank: PlacedStructure = fresh.map(&"farm").structures_of(&"round_tank")[0]
	var lsys: LivestockSystem = LivestockSystem.of(fresh)
	var before: int = fresh.state_hash()
	assert_eq(StockFryCommand.new(&"farm", tank.id, &"salmon", 5).validate(fresh), "")
	assert_eq(lsys.tank_ids(), [] as Array[int], "a dry run registers nothing")
	assert_eq(fresh.state_hash(), before)
	# Applied on the very first tick, before the system scanned the grid.
	fresh.commands.push(StockFryCommand.new(&"farm", tank.id, &"salmon", 5))
	fresh.step()
	assert_eq(lsys.tank(tank.id).fish_count(), 5)
	assert_false(lsys.tank(tank.id).connected, "the starting tank's pipe ends at an unbuilt sea intake")


# --- FeedTank ------------------------------------------------------------------------

func test_feed_tank_takes_feed_from_storage() -> void:
	assert_eq(_run(FeedTankCommand.new(MAP, tank_id)), "The tank is empty")
	assert_eq(_run(StockFryCommand.new(MAP, tank_id, &"salmon", 20)), "")
	assert_eq(_run(FeedTankCommand.new(MAP, tank_id)), "No feed_pellet in storage (order some from the supplier)")
	var shelf: int = LivestockTestSupport.place(world, &"storage_shelf", Vector2i(12, 12))
	assert_eq(Inventory.put_at(world, MAP, Vector2i(12, 12), ItemStack.of(&"feed_pellet", 25)), 25)
	var coins: int = WalletSystem.balance(world)
	assert_eq(_run(FeedTankCommand.new(MAP, tank_id, 10)), "")
	assert_eq(WalletSystem.balance(world), coins, "no coins change hands: the feed comes from the shelf")
	assert_eq(world.map(MAP).structure(shelf).def_id, &"storage_shelf")
	assert_eq(Inventory.count_at(world, MAP, Vector2i(12, 12), &"feed_pellet"), 15)
	var fed: Array[SimEvent] = _events(LivestockSystem.EVENT_FED)
	assert_eq(fed.size(), 1)
	assert_eq(fed[0].entity, tank_id)
	assert_eq(DataRead.as_string(fed[0].data.get("item")), "feed_pellet")
	assert_eq(DataRead.as_float(fed[0].data.get("amount")), 10.0)
	assert_eq(_run(FeedTankCommand.new(MAP, tank_id)), "", "fill up with what is left")
	assert_almost_eq(ls.tank(tank_id).feed, 25.0, 0.01, "only 15 more were in stock")
	assert_eq(_run(FeedTankCommand.new(MAP, tank_id)), "No feed_pellet in storage (order some from the supplier)")
	assert_eq(Inventory.put_at(world, MAP, Vector2i(12, 12), ItemStack.of(&"feed_pellet", 50)), 50)
	assert_eq(_run(FeedTankCommand.new(MAP, tank_id)), "")
	assert_almost_eq(ls.tank(tank_id).feed, 40.0, 0.01, "hopper capacity 40")
	assert_eq(_run(FeedTankCommand.new(MAP, tank_id)), "The feed hopper is full")


# --- HarvestTank -----------------------------------------------------------------------

func _stock_at_progress(progress: float) -> TankState:
	assert_eq(_run(StockFryCommand.new(MAP, tank_id, &"salmon", 20)), "")
	var t: TankState = ls.tank(tank_id)
	t.cohort.progress = progress
	return t


func test_partial_harvest_takes_only_fish_at_or_above_the_threshold() -> void:
	var t: TankState = _stock_at_progress(0.98)
	var weights: Array[float] = []
	for i: int in 20:
		weights.append(t.cohort.weight_of(salmon, i))
	var expected: int = 0
	for w: float in weights:
		if w >= salmon.market_weight_kg:
			expected += 1
	assert_eq(expected, 6, "fish growing >= 2 % faster than the median are at 4 kg at progress 0.98")
	assert_eq(_run(HarvestTankCommand.new(MAP, tank_id, salmon.market_weight_kg)), "")
	var ev: Array[SimEvent] = _events(LivestockSystem.EVENT_HARVESTED)
	assert_eq(ev.size(), 1)
	assert_eq(DataRead.as_int(ev[0].data.get("fish")), 6)
	assert_eq(DataRead.as_int(ev[0].data.get("qty")), 6, "market-size fish give one whole salmon each")
	assert_true(DataRead.as_bool(ev[0].data.get("partial")))
	assert_eq(t.fish_count(), 14)
	for i: int in t.fish_count():
		assert_lt(t.cohort.weight_of(salmon, i), salmon.market_weight_kg, "every fish left is under 4 kg")
	assert_eq(t.output_count(&"salmon"), 6)
	assert_eq(ls.fish_harvested_total, 6)


func test_partial_harvest_below_market_size_counts_by_weight() -> void:
	var t: TankState = _stock_at_progress(0.98)
	var threshold: float = 3.9
	var taken_kg: float = 0.0
	var taken: int = 0
	for i: int in 20:
		var w: float = t.cohort.weight_of(salmon, i)
		if w >= threshold:
			taken += 1
			taken_kg += w
	assert_eq(_run(HarvestTankCommand.new(MAP, tank_id, threshold)), "")
	assert_eq(t.fish_count(), 20 - taken)
	assert_eq(t.output_count(&"salmon"), floori(taken_kg / salmon.market_weight_kg + 0.000001))
	assert_lt(t.output_count(&"salmon"), taken, "a 3.9 kg fish isn't a whole 4 kg salmon")
	for i: int in t.fish_count():
		assert_lt(t.cohort.weight_of(salmon, i), threshold)


func test_partial_harvest_with_no_fish_big_enough_is_rejected() -> void:
	_stock_at_progress(0.5)
	assert_eq(_run(HarvestTankCommand.new(MAP, tank_id, 4.0)), "No fish weigh 4 kg or more yet")
	assert_eq(ls.tank(tank_id).fish_count(), 20)


func test_full_harvest_empties_the_tank_and_harvesting_fry_is_no_exploit() -> void:
	var t: TankState = _stock_at_progress(0.5)
	var kg: float = t.cohort.biomass_kg(salmon)
	assert_eq(_run(HarvestTankCommand.new(MAP, tank_id)), "")
	assert_false(t.is_stocked(), "empty after a full harvest")
	assert_null(t.cohort)
	assert_eq(t.output_count(&"salmon"), floori(kg / salmon.market_weight_kg), "half-grown fish: half the salmon")
	assert_eq(_run(HarvestTankCommand.new(MAP, tank_id)), "The tank is empty")
	assert_eq(_run(StockFryCommand.new(MAP, tank_id, &"salmon", 20)), "", "it can be restocked")


func test_the_grade_comes_from_lifetime_conditions() -> void:
	var t: TankState = _stock_at_progress(1.06)
	t.cohort.quality_sum = 1.0 * 1000.0
	t.cohort.quality_min = 1000.0
	assert_eq(ls.grade_of(world, tank_id), 1, "ideal water and plain pellets: B")
	t.cohort.quality_sum = 0.7 * 1000.0
	assert_eq(ls.grade_of(world, tank_id), 0, "poor water: C")
	ls.harvest(world, tank_id, 0.0)
	assert_eq(t.output.stacks[0].grade, 0)
	assert_eq(t.output.stacks[0].item, &"salmon")
	assert_eq(t.output.stacks[0].freshness, 100.0)


func test_take_output_hands_items_over() -> void:
	_stock_at_progress(1.06)
	ls.harvest(world, tank_id, 0.0)
	var first: Array[ItemStack] = ls.take_output(tank_id, &"salmon", 5)
	assert_eq(first.size(), 1)
	assert_eq(first[0].qty, 5)
	assert_eq(ls.tank(tank_id).output_count(&"salmon"), 15)
	var rest: Array[ItemStack] = ls.take_output(tank_id, &"salmon")
	assert_eq(rest[0].qty, 15)
	assert_eq(ls.tank(tank_id).output.stacks.size(), 0)
	assert_eq(ls.take_output(tank_id, &"salmon").size(), 0)


# --- water link placeholder ------------------------------------------------------------

func test_a_pipe_run_connects_a_tank_to_a_source() -> void:
	var far: int = LivestockTestSupport.place(world, &"round_tank", Vector2i(10, 3))
	var tank_b: TankState = ls.tank(far)
	assert_false(tank_b.connected, "nothing reaches x 10-12")
	for x: int in range(5, 11):
		LivestockTestSupport.place(world, &"pipe", Vector2i(x, 6))
	assert_false(tank_b.connected, "a pipe run along y 6 with no source on it")
	LivestockTestSupport.place(world, &"pipe", Vector2i(2, 6))
	assert_false(tank_b.connected, "(2, 6) touches tank A, but water doesn't pass through tanks")
	for x: int in range(3, 5):
		LivestockTestSupport.place(world, &"pipe", Vector2i(x, 6))
	assert_false(tank_b.connected, "x 2-10 on y 6, still no source")
	LivestockTestSupport.place(world, &"sea_intake", Vector2i(1, 6))
	assert_true(tank_b.connected, "pipe run to a sea intake")
	assert_eq(tank_b.source.salinity, &"salt")
	assert_eq(tank_b.source.temp_c, world.content.balance().livestock.sea_temp_c)
	assert_eq(_run(RemoveStructureCommand.new(MAP, world.map(MAP).occupant(WorldGrid.Layer.PIPE, 7, 6))), "")
	assert_false(tank_b.connected, "a removed pipe breaks the link")


func test_well_water_is_fresh_and_mixed_sources_are_brackish() -> void:
	var lone: int = LivestockTestSupport.place(world, &"round_tank", Vector2i(10, 10))
	LivestockTestSupport.place(world, &"well_pump", Vector2i(13, 11))
	var t: TankState = ls.tank(lone)
	assert_true(t.connected)
	assert_eq(t.source.salinity, &"fresh")
	assert_eq(t.source.temp_c, 12.0, "the well's fixed 12 C (CONTENT 4)")
	assert_eq(_run(StockFryCommand.new(MAP, lone, &"salmon", 5)), "", "allowed, but...")
	world.step()
	var limiting: String = DataRead.as_string(ls.condition_report(world, lone).get("limiting"))
	assert_eq(limiting, "salinity", "...salmon can't grow in fresh water")
	LivestockTestSupport.place(world, &"well_pump", Vector2i(5, 4))
	assert_eq(ls.tank(tank_id).source.salinity, &"brackish", "sea intake and well together")
	assert_eq(ls.tank(tank_id).source_ids.size(), 2)


func test_removing_a_stocked_tank_loses_its_fish_with_an_event() -> void:
	assert_eq(_run(StockFryCommand.new(MAP, tank_id, &"salmon", 7)), "")
	assert_eq(_run(RemoveStructureCommand.new(MAP, tank_id)), "")
	var lost: Array[SimEvent] = _events(LivestockSystem.EVENT_FISH_LOST)
	assert_eq(lost.size(), 1)
	assert_eq(DataRead.as_int(lost[0].data.get("count")), 7)
	assert_eq(DataRead.as_string(lost[0].data.get("reason")), "removed")
	assert_null(ls.tank(tank_id))


# --- command logs ----------------------------------------------------------------------

func test_commands_survive_a_json_round_trip() -> void:
	var by_tile: HarvestTankCommand = HarvestTankCommand.new(MAP, EntityStore.NONE, 3.5)
	by_tile.at = Vector2i(3, 4)
	var cmds: Array[SimCommand] = [
		StockFryCommand.new(MAP, 12, &"salmon", 20),
		FeedTankCommand.new(MAP, 12, 15),
		HarvestTankCommand.new(MAP, 12, 4.0),
		by_tile,
		WaterChangeCommand.new(MAP, 12),
	]
	for cmd: SimCommand in cmds:
		var text: String = JSON.stringify(cmd.to_dict())
		var back: SimCommand = SimCommand.from_dict(DataRead.as_dict(JSON.parse_string(text)))
		assert_not_null(back, text)
		assert_eq(back.to_dict(), cmd.to_dict(), text)
