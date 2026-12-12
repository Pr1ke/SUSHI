extends GutTest
## M1-10 step 4: customers survive save/load mid-rush and fast-forward keeps up
## (design §9). The save round trip copies tests/integration/test_storage_save.gd:
## JSON through SaveDocument, equal hashes right after loading and after more
## live ticks.

const SHACK: StringName = NewGame.SHACK
## Outcome counters a group can end in (design §10).
const OUTCOME_FIELDS: Array[StringName] = [&"ate", &"left_patience", &"walked_out", &"no_dish",
		&"closed_out", &"turned_away", &"stuck"]


var world: SimWorld


func before_each() -> void:
	world = CustomerTestSupport.world(5)


func _reload(w: SimWorld) -> SimWorld:
	var doc: SaveDocument = SaveDocument.from_json(SaveDocument.from_world(w).to_json())
	assert_true(doc.is_ok(), doc.error)
	return doc.to_world()


func _advance(w: SimWorld, minutes: float) -> void:
	for i: int in GameClock.ticks_from_minutes(minutes):
		w.step()


## A world saved mid-lunch-rush, loaded and run 600 more ticks, keeps the same
## state_hash as the original run (design §9; the flow must be pure data).
func test_save_mid_rush_continues_identically() -> void:
	CustomerTestSupport.run_to(world, 11, 0)
	DebugStubPassCommand.new(SHACK, 5.0).apply(world)
	_advance(world, 75.0)                   # 12:15, the rush is on
	var r: RestaurantState = CustomerTestSupport.restaurant(world)
	assert_gt(r.groups.size() + r.stats.arrived, 0, "groups arrived before the save")
	var loaded: SimWorld = _reload(world)
	_advance(world, 72.0)                  # 600 ticks = 72 game minutes
	_advance(loaded, 72.0)
	assert_eq(loaded.state_hash(), world.state_hash(), "equal after the reload")
	_advance(world, 120.0)
	_advance(loaded, 120.0)
	assert_eq(loaded.state_hash(), world.state_hash(), "equal two hours later")


## Two hours of fast-forward from 11:00 on a weekday with the stub pass: groups
## arrive and eat (design §9). Fast-forward and live play can't give equal
## stats: the 1-minute sub-steps move timers and walks at a different grain, so
## the [code]customers[/code] RNG is drawn in a different order and the Poisson
## draws differ. The arrival counts stay in the same band, and after the
## stragglers finish both worlds are empty with every arrival holding an outcome.
func test_fast_forward_two_hours_of_lunch() -> void:
	var coarse: SimWorld = CustomerTestSupport.world(5)
	var fine: SimWorld = CustomerTestSupport.world(5)
	for w: SimWorld in [coarse, fine]:
		CustomerTestSupport.run_to(w, 11, 0)
		DebugStubPassCommand.new(SHACK, 5.0).apply(w)
	CustomerTestSupport.advance(coarse, 120.0)      # live, tick by tick
	for i: int in 4:                                # 2 hours as 30-minute steps
		fine.fast_forward_step(30.0)
	var live: RestaurantState = CustomerTestSupport.restaurant(coarse)
	var ff: RestaurantState = CustomerTestSupport.restaurant(fine)
	assert_gt(live.stats.arrived, 0, "groups arrived")
	assert_gt(ff.stats.arrived, 0, "and groups arrived under fast-forward")
	assert_true(ff.stats.arrived >= live.stats.arrived * 0.5 and ff.stats.arrived <= live.stats.arrived * 1.5,
			"fast-forward saw %d groups against live's %d (within 50%%..150%%)" % [ff.stats.arrived, live.stats.arrived])
	assert_gt(ff.stats.ate, 0, "and some ate")
	# Let the stragglers finish: both worlds to 15:00, after the 14:30 close and
	# before the 17:00 dinner opening.
	for i: int in 1000:                            # 2 hours live
		coarse.step()
	for i: int in 2:                               # ... and 2 hours of fast-forward
		fine.fast_forward_step(60.0)
	assert_eq(fine.clock.minute_of_day_whole(), coarse.clock.minute_of_day_whole(), "both worlds at 15:00")
	var census_live: Dictionary = live.stats.to_dict()
	var census_ff: Dictionary = ff.stats.to_dict()
	var arrived_live: int = DataRead.as_int(census_live.get("arrived"))
	var arrived_ff: int = DataRead.as_int(census_ff.get("arrived"))
	var total_live: int = 0
	var total_ff: int = 0
	for field: StringName in OUTCOME_FIELDS:
		total_live += DataRead.as_int(census_live.get(field))
		total_ff += DataRead.as_int(census_ff.get(field))
	assert_eq(total_live, arrived_live, "every live arrival has an outcome")
	assert_eq(live.groups.size(), 0, "nobody is left inside the live world")
	assert_eq(total_ff, arrived_ff, "every fast-forwarded arrival has an outcome")
	assert_eq(ff.groups.size(), 0, "nobody is left inside the fast-forwarded world")
	var ff_outs: int = census_ff.get("ate") + census_ff.get("left_patience") + census_ff.get("walked_out") \
			+ census_ff.get("closed_out")
	var live_outs: int = census_live.get("ate") + census_live.get("left_patience") + census_live.get("walked_out") \
			+ census_live.get("closed_out")
	assert_true(ff_outs >= live_outs * 0.5 and ff_outs <= live_outs * 1.5,
			"the same groups ended the same way (fast-forward %d against live's %d)" % [ff_outs, live_outs])


## A fast-forward step replays the minutes it covers (design §9). The clock is
## already at the end of the step when the restaurant fast-forwards, so the
## sub-steps start dt_min earlier: the hour from 16:00 to 17:00 draws arrivals
## only at 17:00, the opening minute, the same as live play. (A window taken
## from the end of the step would replay 17:01..18:00, an hour of arrivals.)
func test_fast_forward_replays_its_own_minutes() -> void:
	var live: SimWorld = CustomerTestSupport.world(5)
	var ff: SimWorld = CustomerTestSupport.world(5)
	for w: SimWorld in [live, ff]:
		CustomerTestSupport.run_to(w, 16, 0)
	CustomerTestSupport.advance(live, 60.0)
	ff.fast_forward_step(60.0)
	var r_live: RestaurantState = CustomerTestSupport.restaurant(live)
	var r_ff: RestaurantState = CustomerTestSupport.restaurant(ff)
	assert_eq(ff.clock.minute_of_day_whole(), 17 * 60, "the step ends at 17:00")
	assert_true(r_ff.is_open, "the shack opened during the step")
	assert_eq(r_ff.stats.arrived, r_live.stats.arrived, "only 17:00 drew arrivals, as in live play")
	assert_lte(r_ff.stats.arrived, 3, "not an hour of arrivals")
