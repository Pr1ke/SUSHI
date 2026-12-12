extends GutTest
## M0-08: every scenario in scenarios/ builds without errors, the same scenario
## always gives the same state hash, and ScenarioRun applies the start time,
## the commands and advance_minutes as documented.


func test_every_shipped_scenario_runs_cleanly() -> void:
	var names: PackedStringArray = PackedStringArray()
	for file: String in DirAccess.get_files_at(ScenarioLoader.DIR):
		if file.ends_with(".json"):
			names.append(file.get_basename())
	assert_true(names.has("empty"), "the empty scenario exists (TECH 10)")
	assert_true(names.has("style_frame"), "the style_frame scenario exists (TECH 10)")
	for scenario_name: String in names:
		var run: ScenarioRun = ScenarioRun.start(ScenarioLoader.load_named(scenario_name))
		assert_eq(run.errors, PackedStringArray(), scenario_name)
		assert_true(run.is_ok(), scenario_name)
		for preset: ScenarioCamera in run.scenario.camera_presets.values():
			assert_not_null(run.world.map(preset.map_id), "%s camera %s shows an existing map" % [scenario_name, preset.name])


func test_a_scenario_loaded_twice_gives_the_same_hash() -> void:
	for scenario_name: String in ["empty", "style_frame", "livestock"]:
		var a: ScenarioRun = ScenarioRun.start(ScenarioLoader.load_named(scenario_name))
		var b: ScenarioRun = ScenarioRun.start(ScenarioLoader.load_named(scenario_name))
		assert_eq(a.world.state_hash(), b.world.state_hash(), "%s: identical state_hash" % scenario_name)
		for i: int in 600:
			a.world.step()
			b.world.step()
		assert_eq(a.world.state_hash(), b.world.state_hash(), "%s: still identical 600 ticks later" % scenario_name)


func test_a_different_seed_gives_a_different_hash() -> void:
	var s: Scenario = ScenarioLoader.load_named("style_frame")
	var a: SimWorld = ScenarioRun.start(s).world
	s.world_seed += 1
	var b: SimWorld = ScenarioRun.start(s).world
	assert_ne(a.state_hash(), b.state_hash())


## M1-10: the lunch rush stages groups for the 6 seats of the shack, so at
## minute 4 several groups still wait in line at the door. The shack's queue
## line fits 6 tiles at a time (the queue rule of has_room), so the two
## families of 2 are turned away when the line is full: 6 groups arrive, and
## the rest queue while the first groups walk to their seats.
func test_lunch_rush_queues_at_minute_four() -> void:
	var run: ScenarioRun = ScenarioRun.start(ScenarioLoader.load_named("lunch_rush"))
	assert_true(run.is_ok(), "\n".join(run.errors))
	var r: RestaurantState = RestaurantSystem.of(run.world).restaurant(NewGame.SHACK)
	var diag: String = "is_open=%s stats=%s" % [r.is_open, r.stats.to_dict()]
	for g: CustomerGroup in r.groups:
		diag += " | group %d %s state=%s state_min=%.1f age=%.1f reason=%s members=%d" % [
				g.id, String(g.segment), String(g.state), g.state_min, g.age_min,
				String(g.leave_reason), g.size()]
	assert_eq(r.groups.size(), 6, diag)
	assert_eq(r.stats.arrived, 6, diag)
	assert_eq(r.stats.turned_away, 3, diag)
	var queued: int = 0
	var people: int = 0
	for g: CustomerGroup in r.groups:
		if g.state == CustomerGroup.QUEUED:
			queued += 1
		people += g.size()
	assert_true(queued >= 1, "at least one group queues at the door")
	assert_true(people >= 8, "at least eight people are in the restaurant")
	print("P04C lunch_rush: queued groups at minute 4: ", queued, " of ", r.groups.size())


## The same eight groups on a new-game shack: how many still queue after the
## same setup (the scenario's clock starts open, a fresh world starts closed).
## Each spawn command runs in its own tick (GridTestSupport.run), so the queue
## line frees up between commands and all eight groups arrive (turned_away = 0,
## unlike the scenario, whose commands run in one tick). The natural arrivals
## run on and only add groups. At minute 4 the three office groups are seated or
## walking while the locals and a family queue at the door (the exact count
## shifts with the natural arrivals; the test prints it and checks the shape).
func test_lunch_rush_queue_on_a_fresh_world() -> void:
	var world: SimWorld = CustomerTestSupport.world(1010)
	CustomerTestSupport.run_to(world, 12, 0)
	var r: RestaurantState = CustomerTestSupport.restaurant(world)
	assert_eq(GridTestSupport.run(world, DebugStubPassCommand.new(NewGame.SHACK, 6.0, 0.75, 90.0)), "")
	assert_eq(GridTestSupport.run(world, DebugSpawnCustomersCommand.new(NewGame.SHACK, &"office", 2, 3)), "")
	assert_eq(GridTestSupport.run(world, DebugSpawnCustomersCommand.new(NewGame.SHACK, &"local", 1, 3)), "")
	assert_eq(GridTestSupport.run(world, DebugSpawnCustomersCommand.new(NewGame.SHACK, &"family", 2, 2)), "")
	assert_eq(r.groups.size(), 8, "the eight spawned groups arrive")
	assert_eq(r.stats.turned_away, 0, "the line frees up between the commands")
	CustomerTestSupport.advance(world, 4.0)
	var queued: int = 0
	for g: CustomerGroup in r.groups:
		if g.state == CustomerGroup.QUEUED:
			queued += 1
	print("P04C fresh shack: after 4 min queued=", queued, " of ", r.groups.size(),
			" stats=", r.stats.to_dict())
	assert_true(queued >= 3, "at least three groups queue at the door")
	assert_true(r.groups.size() >= 6, "at least six groups are still in")


## The same eight groups through the flow's own step (the scenario path) on a
## fresh closed shack: opened at minute 0, queued groups removed at minute 10.
func test_lunch_rush_queue_through_the_flow() -> void:
	var world: SimWorld = CustomerTestSupport.world(1010)
	world.clock.skip_to_time_of_day(12, 0)
	var r: RestaurantState = CustomerTestSupport.restaurant(world)
	var system: RestaurantSystem = RestaurantSystem.of(world)
	CustomerFlow.step(world, system, r, 0.0, 720)   # opens at minute 0 (is_open flips)
	r.stub_pass = {"minutes": 6.0, "quality": 0.75, "freshness": 90.0}
	for i: int in 3:
		CustomerFlow.spawn(world, system, r, &"office", 2)
	for i: int in 3:
		CustomerFlow.spawn(world, system, r, &"local", 1)
	for i: int in 2:
		CustomerFlow.spawn(world, system, r, &"family", 2)
	assert_eq(r.groups.size(), 8, "eight groups spawned")
	var tick: int = 0
	for minute: int in 40:
		if minute > 0:
			CustomerFlow.step(world, system, r, 0.0, minute)   # the minute boundary
		for i: int in 10:
			world.step()
			tick += 1
	var queued: int = 0
	for g: CustomerGroup in r.groups:
		if g.state == CustomerGroup.QUEUED:
			queued += 1
	print("P04C flow: tick=", tick, " queued=", queued, " of ", r.groups.size(),
			" is_open=", r.is_open, " stats=", r.stats.to_dict())
	assert_true(queued >= 1, "at least one group queues at the door")


func test_style_frame_builds_its_placeholder_structures() -> void:
	var run: ScenarioRun = ScenarioRun.start(ScenarioLoader.load_named("style_frame"))
	var farm: WorldGrid = run.world.map(NewGame.FARM)
	assert_eq(farm.structures_of(&"sea_intake").size(), 1, "sea intake at the end of the pipe run")
	assert_eq(farm.structures_of(&"round_tank").size(), 2, "starting tank + one more")
	assert_eq(farm.structures_of(&"paddy_plot").size(), 1, "a paddy")
	assert_eq(farm.structures_of(&"fillet_station").size(), 1)
	assert_eq(farm.structures_of(&"pipe").size(), 9, "6 starting pipes + 3")
	assert_eq(farm.structures_of(&"well_pump").size(), 1, "new-game structures are kept")
	assert_eq(farm.structures_of(&"shack").size(), 1)
	assert_eq(WalletSystem.balance(run.world), 20000 - 3000 - 4000 - 3 * 20 - 1500, "costs paid")
	assert_eq(run.world.clock.time_string(), "17:30", "starts at golden hour (one tick = 0.12 min)")


func test_start_time_commands_and_advance() -> void:
	var s: Scenario = ScenarioLoader.parse("""{
		"seed": 3, "time": "12:00", "advance_minutes": 60,
		"commands": [{"type": "place_structure", "args": {"map": "farm", "def": "pipe", "x": 50, "y": 120}}]
	}""", "t.json")
	assert_true(s.is_valid(), "\n".join(s.errors))
	var run: ScenarioRun = ScenarioRun.start(s)
	assert_true(run.is_ok(), "\n".join(run.errors))
	assert_eq(run.world.tick, 1 + 500, "one tick for the commands, then 60 minutes")
	assert_eq(run.world.clock.day(), 1)
	assert_eq(run.world.clock.hour(), 13)
	assert_ne(run.world.map(NewGame.FARM).occupant(WorldGrid.Layer.PIPE, 50, 120), EntityStore.NONE,
			"the pipe was placed")


func test_no_commands_means_no_tick() -> void:
	var run: ScenarioRun = ScenarioRun.start(ScenarioLoader.parse("{\"seed\": 3}", "t.json"))
	assert_eq(run.world.tick, 0)
	assert_eq(run.world.state_hash(), NewGame.create_world(3).state_hash(), "the plain new game")


func test_a_rejected_command_gives_one_clear_line() -> void:
	var s: Scenario = ScenarioLoader.parse("""{"seed": 3, "commands": [
		{"type": "place_structure", "args": {"map": "farm", "def": "pipe", "x": 50, "y": 120}},
		{"type": "place_structure", "args": {"map": "farm", "def": "round_tank", "x": 2, "y": 2}},
		{"type": "place_structure", "args": {"map": "attic", "def": "pipe", "x": 1, "y": 1}}
	]}""", "rej.json")
	assert_true(s.is_valid(), "\n".join(s.errors))
	var run: ScenarioRun = ScenarioRun.start(s)
	assert_false(run.is_ok())
	assert_eq(run.errors.size(), 2, "\n".join(run.errors))
	if run.errors.size() == 2:
		assert_string_contains(run.errors[0], "rej.json: commands[1] (place_structure): rejected: ")
		assert_string_contains(run.errors[1], "rej.json: commands[2] (place_structure): rejected: Unknown map \"attic\"")
	assert_not_null(run.world, "the world is still built")


func test_an_invalid_scenario_is_not_run() -> void:
	var run: ScenarioRun = ScenarioRun.start(ScenarioLoader.parse("{}", "bad.json"))
	assert_null(run.world)
	assert_eq(run.errors.size(), 1)
	assert_false(run.is_ok())
