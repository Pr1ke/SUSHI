extends GutTest
## M1-01 acceptance: determinism and the save round trip with livestock present,
## and the fast-forward model staying conservative (TECH §7). World: the
## `livestock` scenario (a connected and an unconnected salmon tank).

const MAP: StringName = &"farm"
## A tile of each scenario tank.
const TANK_A: Vector2i = Vector2i(42, 116)
const TANK_B: Vector2i = Vector2i(42, 120)


func _scenario_world(world_seed: int = -1) -> SimWorld:
	var s: Scenario = ScenarioLoader.load_named("livestock")
	if world_seed >= 0:
		s.world_seed = world_seed
	var run: ScenarioRun = ScenarioRun.start(s)
	assert_true(run.is_ok(), "\n".join(run.errors))
	return run.world


func _tank(world: SimWorld, tile: Vector2i) -> TankState:
	var id: int = world.map(MAP).occupant(WorldGrid.Layer.BUILDING, tile.x, tile.y)
	return LivestockSystem.of(world).tank(id)


## Commands at fixed ticks, the same in every run: a water change on the bad tank,
## a top-up of the good tank's feed, and a partial harvest.
func _script_for(tick: int) -> Array[SimCommand]:
	var out: Array[SimCommand] = []
	match tick:
		6000:
			var wc: WaterChangeCommand = WaterChangeCommand.new(MAP)
			wc.at = TANK_B
			out.append(wc)
		20000:
			var feed: FeedTankCommand = FeedTankCommand.new(MAP)
			feed.at = TANK_A
			out.append(feed)
		35000:
			var harvest: HarvestTankCommand = HarvestTankCommand.new(MAP, EntityStore.NONE, 4.0)
			harvest.at = TANK_A
			out.append(harvest)
	return out


func _run_until(world: SimWorld, until_tick: int) -> void:
	while world.tick < until_tick:
		for cmd: SimCommand in _script_for(world.tick):
			world.commands.push(cmd)
		world.step()


func test_the_same_seed_and_commands_give_the_same_hash() -> void:
	var a: SimWorld = _scenario_world()
	var b: SimWorld = _scenario_world()
	_run_until(a, 36000)
	_run_until(b, 36000)
	assert_eq(a.state_hash(), b.state_hash())
	var ls: LivestockSystem = LivestockSystem.of(a)
	assert_gt(ls.fish_harvested_total, 0, "the partial harvest ran")
	assert_gt(ls.fish_lost_total, 0, "the unconnected tank lost fish")
	var c: SimWorld = _scenario_world(4242)
	_run_until(c, 36000)
	assert_ne(c.state_hash(), a.state_hash(), "another seed differs")


func test_save_round_trip_with_livestock_present() -> void:
	var world: SimWorld = _scenario_world()
	StaffSystem.of(world).auto_jobs = false   # M1-06: this test is about the save round trip, not the Owner's chores
	_run_until(world, 36001)
	var tank_a: TankState = _tank(world, TANK_A)
	assert_gt(tank_a.output.stacks.size(), 0, "harvested fish wait in the output buffer")
	assert_true(_tank(world, TANK_B).is_stocked(), "the bad tank still has fish")
	var text: String = SaveDocument.from_world(world).to_json()
	var doc: SaveDocument = SaveDocument.from_json(text)
	assert_true(doc.is_ok(), doc.error)
	var loaded: SimWorld = doc.to_world()
	assert_eq(loaded.state_hash(), world.state_hash(), "equal right after loading")
	var loaded_a: TankState = _tank(loaded, TANK_A)
	assert_eq(loaded_a.output.stacks[0].to_dict(), tank_a.output.stacks[0].to_dict(), "items survive")
	assert_eq(loaded_a.cohort.to_dict(), tank_a.cohort.to_dict(), "the cohort survives")
	assert_false(loaded_a.connected, "water links aren't saved...")
	world.step()
	loaded.step()
	assert_true(_tank(loaded, TANK_A).connected, "...and come back from the grid on the first tick")
	assert_false(_tank(loaded, TANK_B).connected)
	_run_until(world, 48000)
	_run_until(loaded, 48000)
	assert_eq(loaded.state_hash(), world.state_hash(), "both worlds run on identically")


func test_fast_forward_never_grows_more_than_live_play() -> void:
	var live: SimWorld = _scenario_world()
	var ff: SimWorld = _scenario_world()
	SimAdvance.run(live, 1440.0, false, [] as Array[SimEvent])
	SimAdvance.run(ff, 1440.0, true, [] as Array[SimEvent])
	assert_eq(ff.tick, live.tick, "both covered one game day")
	var live_a: TankState = _tank(live, TANK_A)
	var ff_a: TankState = _tank(ff, TANK_A)
	assert_lte(ff_a.cohort.progress, live_a.cohort.progress, "catch-up is conservative")
	assert_almost_eq(ff_a.cohort.progress, live_a.cohort.progress * 0.85, live_a.cohort.progress * 0.02,
			"by the 0.85 efficiency factor (CONTENT 1)")
	assert_almost_eq(ff_a.feed, live_a.feed, 0.05, "feed is eaten at the same rate")
	assert_almost_eq(ff_a.water.nutrients, live_a.water.nutrients, 1.0, "the water follows the same model")
	var live_b: TankState = _tank(live, TANK_B)
	var ff_b: TankState = _tank(ff, TANK_B)
	assert_lte(ff_b.cohort.progress, live_b.cohort.progress)
	assert_almost_eq(ff_b.cohort.stress, live_b.cohort.stress, 0.02, "stress builds the same way")
	var ls_live: LivestockSystem = LivestockSystem.of(live)
	var ls_ff: LivestockSystem = LivestockSystem.of(ff)
	assert_lte(ls_ff.total_biomass_kg(ff), ls_live.total_biomass_kg(live))


func test_24_days_of_fast_forward_are_quick_and_stay_bounded() -> void:
	var world: SimWorld = _scenario_world()
	var start: int = Time.get_ticks_msec()
	SimAdvance.run(world, 24.0 * 1440.0, true, [] as Array[SimEvent])
	var ms: int = Time.get_ticks_msec() - start
	assert_lt(ms, 2000, "24 game days (1,152 steps) of catch-up for two tanks: %d ms" % ms)
	for tile: Vector2i in [TANK_A, TANK_B]:
		var t: TankState = _tank(world, tile)
		assert_between(t.water.nutrients, 0.0, 100.0)
		assert_between(t.water.oxygen, 0.0, 20.0)
		if t.is_stocked():
			assert_between(t.cohort.health, 0.0, 1.0)


func test_reloads_at_odd_ticks_keep_the_hash_and_the_future() -> void:
	var reference: SimWorld = _scenario_world()
	var reloaded: SimWorld = _scenario_world()
	for save_at: int in [777, 12345, 23456, 31111]:
		_run_until(reference, save_at)
		_run_until(reloaded, save_at)
		reloaded = SaveDocument.from_json(SaveDocument.from_world(reloaded).to_json()).to_world()
		assert_eq(reloaded.state_hash(), reference.state_hash(), "equal after a reload at tick %d" % save_at)
	_run_until(reference, 40000)
	_run_until(reloaded, 40000)
	assert_eq(reloaded.state_hash(), reference.state_hash(), "four reloads later, still identical")
