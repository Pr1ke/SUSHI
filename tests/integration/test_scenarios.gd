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
