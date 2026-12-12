extends GutTest
## M0-11: the debug console's registry (automatic discovery, registration rules,
## completion), line parsing ([ConsoleArgs]) and the TECH §10 commands, run
## against a plain [ConsoleContext] and against the SimDriver autoload.

const EXPECTED: Array[String] = ["coins", "ff", "help", "scenario", "spawn", "speed", "time", "unlock"]


func _ctx() -> ConsoleContext:
	var run: ScenarioRun = ScenarioRun.start(ScenarioLoader.load_named("empty"))
	return ConsoleContext.new(run.world)


func _exec(ctx: ConsoleContext, line: String) -> ConsoleReply:
	return ConsoleRegistry.shared().execute(line, ctx)


# --- parsing ---------------------------------------------------------------

func test_tokenize_splits_on_spaces_and_groups_quotes() -> void:
	assert_eq(ConsoleArgs.tokenize("  ff   1d  live "), PackedStringArray(["ff", "1d", "live"]))
	assert_eq(ConsoleArgs.tokenize("scenario save \"my farm\""), PackedStringArray(["scenario", "save", "my farm"]))
	assert_eq(ConsoleArgs.tokenize("say \"\""), PackedStringArray(["say", ""]))
	assert_eq(ConsoleArgs.tokenize("a \"b c"), PackedStringArray(["a", "b c"]), "an unclosed quote runs to the end")
	assert_eq(ConsoleArgs.tokenize(""), PackedStringArray())


func test_parse_duration() -> void:
	var cases: Dictionary[String, float] = {
		"1d": 1440.0, "6h": 360.0, "90m": 90.0, "90": 90.0, "1d6h30m": 1830.0, "1.5h": 90.0, "2H": 120.0,
	}
	for text: String in cases:
		assert_almost_eq(ConsoleArgs.parse_duration(text), cases[text], 0.0001, text)
	for bad: String in ["", "d", "1x", "1d2", "-1h", "0", "0h", "1.2.3h", "h1"]:
		assert_eq(ConsoleArgs.parse_duration(bad), -1.0, "'%s' is rejected" % bad)


func test_format_duration() -> void:
	assert_eq(ConsoleArgs.format_duration(1440.0), "1d")
	assert_eq(ConsoleArgs.format_duration(1830.0), "1d 6h 30m")
	assert_eq(ConsoleArgs.format_duration(45.0), "45m")


# --- registry ----------------------------------------------------------------

func test_shared_registry_finds_every_tech_10_command() -> void:
	var names: PackedStringArray = ConsoleRegistry.shared().names()
	for cmd_name: String in EXPECTED:
		assert_true(names.has(cmd_name), "'%s' is registered" % cmd_name)
	assert_false(names.has("echo"), "test-only commands under res://tests/ are not discovered")
	var sorted: PackedStringArray = names.duplicate()
	sorted.sort()
	assert_eq(names, sorted, "names are sorted")


func test_a_new_command_class_registers_without_a_list() -> void:
	var reg: ConsoleRegistry = ConsoleRegistry.new()
	assert_true(reg.register(EchoConsoleCommand.new()))
	assert_true(reg.register(EchoConsoleCommand.new()), "registering the same class twice is harmless")
	var reply: ConsoleReply = reg.execute("ECHO a \"b c\"", ConsoleContext.new(SimWorld.new(1)))
	assert_true(reply.success)
	assert_eq(reply.text, "a|b c", "names are case-insensitive; quotes group words")


func test_duplicate_and_bad_names_are_refused() -> void:
	var reg: ConsoleRegistry = ConsoleRegistry.new()
	assert_true(reg.register(EchoConsoleCommand.new()))
	assert_false(reg.register(EchoTwinConsoleCommand.new()), "another class with the same name")
	assert_push_error("defined twice")
	for bad: String in ["Loud", "two words"]:
		var twin: EchoTwinConsoleCommand = EchoTwinConsoleCommand.new()
		twin.name_override = bad
		assert_false(reg.register(twin), bad)
	assert_push_error("bad command name 'Loud'")
	assert_push_error("bad command name 'two words'")
	assert_false(reg.register(null))
	assert_push_error("not a ConsoleCommand")
	assert_eq(reg.names(), PackedStringArray(["echo"]))


func test_complete_and_unknown_commands() -> void:
	var reg: ConsoleRegistry = ConsoleRegistry.shared()
	assert_eq(reg.complete("s"), PackedStringArray(["scenario", "spawn", "speed"]))
	assert_eq(reg.complete("FF"), PackedStringArray(["ff"]))
	var reply: ConsoleReply = reg.execute("speeed 4", _ctx())
	assert_false(reply.success)
	assert_string_contains(reply.text, "Unknown command 'speeed'")
	assert_string_contains(reply.text, "speed")
	assert_true(reg.execute("   ", _ctx()).success, "an empty line is a no-op")


func test_help_lists_every_command_and_explains_one() -> void:
	var ctx: ConsoleContext = _ctx()
	var reply: ConsoleReply = _exec(ctx, "help")
	assert_true(reply.success)
	for cmd_name: String in EXPECTED:
		assert_string_contains(reply.text, cmd_name)
	var one: ConsoleReply = _exec(ctx, "help ff")
	assert_true(one.success)
	assert_string_contains(one.text, "live")
	assert_false(_exec(ctx, "help nope").success)


# --- commands on a plain world -----------------------------------------------

func test_coins_goes_through_a_sim_command() -> void:
	var ctx: ConsoleContext = _ctx()
	var world: SimWorld = ctx.get_world()
	assert_string_contains(_exec(ctx, "coins").text, "coins: %d" % WalletSystem.balance(world))
	var reply: ConsoleReply = _exec(ctx, "coins 500")
	assert_true(reply.success, reply.text)
	assert_eq(world.commands.size(), 1, "queued, not written directly")
	assert_true(world.commands.pending()[0] is DebugSetCoinsCommand)
	world.step()
	assert_eq(WalletSystem.balance(world), 500)
	assert_true(_exec(ctx, "coins +250").success)
	world.step()
	assert_eq(WalletSystem.balance(world), 750)
	assert_true(_exec(ctx, "coins -50").success)
	world.step()
	assert_eq(WalletSystem.balance(world), 700)
	assert_false(_exec(ctx, "coins -5000").success, "would go negative")
	assert_false(_exec(ctx, "coins lots").success)
	assert_eq(world.commands.size(), 0, "failed commands queue nothing")


func test_time_goes_through_a_sim_command() -> void:
	var ctx: ConsoleContext = _ctx()
	var world: SimWorld = ctx.get_world()
	assert_string_contains(_exec(ctx, "time").text, "day 1")
	assert_true(_exec(ctx, "time 18:00").success)
	assert_true(world.commands.pending()[0] is DebugSetTimeCommand)
	world.step()
	assert_eq(world.clock.time_string(), "18:00")
	assert_false(_exec(ctx, "time 25:00").success)
	assert_false(_exec(ctx, "time 6").success)


func test_speed_accepts_up_to_64_and_zero_pauses() -> void:
	var ctx: ConsoleContext = _ctx()
	assert_true(_exec(ctx, "speed 16").success)
	assert_eq(ctx.get_speed(), 16.0)
	assert_true(_exec(ctx, "speed 64").success)
	assert_eq(ctx.get_speed(), 64.0)
	assert_false(_exec(ctx, "speed 65").success)
	assert_false(_exec(ctx, "speed -1").success)
	assert_false(_exec(ctx, "speed fast").success)
	assert_true(_exec(ctx, "speed 0").success)
	assert_true(ctx.is_paused())
	assert_eq(ctx.get_speed(), 64.0, "pausing keeps the speed")
	assert_string_contains(_exec(ctx, "speed").text, "paused")


func test_ff_one_day_on_the_empty_scenario_advances_one_game_day() -> void:
	for line: String in ["ff 1d", "ff 1d live"]:
		var ctx: ConsoleContext = _ctx()
		var world: SimWorld = ctx.get_world()
		var day: int = world.clock.day()
		var time: String = world.clock.time_string()
		var tick: int = world.tick
		var reply: ConsoleReply = _exec(ctx, line)
		assert_true(reply.success, reply.text)
		assert_eq(world.clock.day(), day + 1, line)
		assert_eq(world.clock.time_string(), time, line)
		assert_eq(world.tick, tick + GameClock.TICKS_PER_DAY, line)
		assert_string_contains(reply.text, "12000 ticks")


func test_ff_rejects_bad_durations() -> void:
	var ctx: ConsoleContext = _ctx()
	var tick: int = ctx.get_world().tick
	for line: String in ["ff", "ff soon", "ff 1d fast", "ff 0h", "ff 1d live extra"]:
		assert_false(_exec(ctx, line).success, line)
	assert_eq(ctx.get_world().tick, tick, "nothing ran")


func test_stubs_say_which_task_brings_them() -> void:
	var ctx: ConsoleContext = _ctx()
	var cases: Dictionary[String, String] = {
		"unlock all": "M3-05", "spawn customer tourist": "M1-10", "scenario save mine": "ScenarioRecorder",
	}
	for line: String in cases:
		var reply: ConsoleReply = _exec(ctx, line)
		assert_false(reply.success, line)
		assert_string_contains(reply.text, "not available until")
		assert_string_contains(reply.text, cases[line])


# --- the in-game context (SimDriver autoload) --------------------------------

func test_driver_context_drives_the_sim_driver() -> void:
	var saved_world: SimWorld = SimDriver.world
	var saved_speed: float = SimDriver.speed
	var saved_paused: bool = SimDriver.paused
	var world: SimWorld = _ctx().get_world()
	SimDriver.set_world(world)
	var ctx: DriverConsoleContext = DriverConsoleContext.new()
	watch_signals(SimDriver)
	assert_true(_exec(ctx, "speed 16").success)
	assert_eq(SimDriver.speed, 16.0, "speed 16 works")
	assert_true(_exec(ctx, "coins 321").success)
	assert_eq(world.commands.size(), 1, "pushed through SimDriver.push_command")
	assert_true(_exec(ctx, "ff 1d").success)
	assert_eq(world.clock.day(), 2)
	assert_eq(WalletSystem.balance(world), 321 - 24 * 13, "the queued command applied during ff, then a day of running costs (pump 5, fridge 3, export dock 5 — M1-17)")
	assert_signal_emitted(SimDriver, "ticks_advanced")
	assert_eq(SimDriver.advance_frame(5.0), 0, "the jump's own wall time is not owed afterwards")
	SimDriver.set_world(saved_world)
	SimDriver.set_speed(saved_speed)
	SimDriver.set_paused(saved_paused)
