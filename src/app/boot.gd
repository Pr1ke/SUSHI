extends Node
## Autoload [code]Boot[/code]: acts on the game's command-line arguments
## ([BootArgs]) at startup. Registered last among the autoloads, so
## [code]SimDriver[/code] and [code]SaveManager[/code] are ready and the main
## scene is not yet built.
## - [code]--scenario[/code]: builds the scenario's world ([ScenarioRun]) and
##   installs it with [code]SimDriver.set_world[/code]. Autosaves are turned
##   off for it, so a scenario never writes over the player's autosaves.
## - [code]--warmup-ticks[/code]: simulates that many ticks after setup.
## - [code]--time[/code]: moves the clock forward to that time of day.
## - [code]--camera[/code]: picks a preset into [member camera]; the
##   [code]WorldView[/code] applies it when it starts.
## - [code]--quit[/code] without [code]--shot[/code]: exits after setup.
##   ([code]--shot[/code] itself is the [code]ShotCapture[/code] autoload's.)
## - [code]--headless-run=<days>[/code]: runs [BalanceRun], writes its CSV and
##   markdown, and exits.
## - [code]--bench=<seconds>[/code]: adds a [BenchProbe] that measures the running
##   game (after a warm-up), writes [code]out/bench/<scenario>.md[/code] and exits.
## Problems are printed as errors. In a scripted run ([method BootArgs.is_scripted])
## the game then exits with code 1; otherwise it keeps running the new game.
## No [code]class_name[/code]: it would clash with the autoload name.

## Prefix of every line this node prints.
const LOG: String = "[boot]"

## The parsed arguments.
var args: BootArgs = BootArgs.new()
## The scenario that was loaded, or null.
var scenario: Scenario = null
## The camera preset to start with, or null for the view's own start view.
var camera: ScenarioCamera = null

var _quitting: bool = false


func _ready() -> void:
	args = BootArgs.parse(OS.get_cmdline_user_args())
	for line: String in args.errors:
		_fail(line)
	if _quitting:
		return
	if args.headless_days > 0:
		_run_balance()
		return
	if not args.scenario.is_empty() and not _load_scenario():
		return
	if args.warmup_ticks > 0:
		_warm_up(args.warmup_ticks)
	if args.has_time():
		_apply_time()
	_pick_camera()
	if args.bench_seconds > 0.0 and not _quitting:
		_start_bench()
		return
	if args.quit and args.shot.is_empty() and not _quitting:
		print("%s setup done; quitting (--quit)" % LOG)
		_quit(0)


## Builds and installs the scenario. Returns false when a scripted run is
## exiting because of a problem.
func _load_scenario() -> bool:
	scenario = ScenarioLoader.load_named(args.scenario)
	if not scenario.is_valid():
		for line: String in scenario.errors:
			_fail(line)
		scenario = null
		return not _quitting
	var run: ScenarioRun = ScenarioRun.start(scenario)
	SimDriver.set_world(run.world)
	SaveManager.autosave_enabled = false
	var w: SimWorld = run.world
	print("%s scenario '%s': seed %d, %d command(s), now day %d %s (tick %d)"
			% [LOG, scenario.name, scenario.world_seed, scenario.commands.size(), w.clock.day(),
			w.clock.time_string(), w.tick])
	for line: String in run.errors:
		_fail(line)
	return not _quitting


## Simulates [param ticks] ticks of the current world before the main scene
## is built (the views then read the warmed-up state).
func _warm_up(ticks: int) -> void:
	var w: SimWorld = SimDriver.world
	for i: int in ticks:
		w.step()
	print("%s warmed up %d tick(s), now day %d %s (tick %d)" % [LOG, ticks, w.clock.day(), w.clock.time_string(), w.tick])


func _apply_time() -> void:
	var clock: GameClock = SimDriver.world.clock
	if clock.hour() == args.time.x and clock.minute() == args.time.y:
		return
	clock.skip_to_time_of_day(args.time.x, args.time.y)
	print("%s --time: clock moved to day %d %s" % [LOG, clock.day(), clock.time_string()])


func _pick_camera() -> void:
	if scenario == null:
		return
	var preset_name: StringName = StringName(args.camera) if not args.camera.is_empty() else scenario.default_camera
	if preset_name.is_empty():
		return
	camera = scenario.camera(preset_name)
	if camera == null:
		_fail("--camera=%s: scenario '%s' has no such camera preset (it has: %s)"
				% [preset_name, scenario.name, ", ".join(scenario.camera_names())])


func _run_balance() -> void:
	var scenario_name: String = args.scenario if not args.scenario.is_empty() else "empty"
	scenario = ScenarioLoader.load_named(scenario_name)
	if not scenario.is_valid():
		for line: String in scenario.errors:
			_fail(line)
		return
	SaveManager.autosave_enabled = false
	print("%s balance run: scenario '%s', %d game day(s)" % [LOG, scenario.name, args.headless_days])
	var run: BalanceRun = BalanceRun.execute(scenario, args.headless_days)
	var stamp: String = args.balance_stamp
	if stamp.is_empty():
		stamp = Time.get_datetime_string_from_system(false, false).replace("-", "").replace("T", "_").replace(":", "")
	var err: Error = run.write_files(BootArgs.resolve_path(args.balance_out), stamp)
	for line: String in run.errors:
		_fail(line)
	if err != OK:
		_fail("balance run: can't write to %s: %s" % [args.balance_out, error_string(err)])
		return
	print("%s %d rows, %d ticks in %.2f s; final hash %d" % [LOG, run.rows.size(), run.ticks_run,
			run.wall_usec / 1000000.0, run.final_hash])
	print("%s csv: %s" % [LOG, run.csv_path])
	print("%s summary: %s" % [LOG, run.md_path])
	_quit(0 if run.is_ok() else 1)


func _start_bench() -> void:
	var probe: BenchProbe = BenchProbe.new()
	probe.scenario_name = scenario.name if scenario != null else "new_game"
	probe.duration_seconds = args.bench_seconds
	probe.warmup_seconds = args.bench_warmup
	var out: String = args.bench_out
	if out.is_empty():
		out = BootArgs.DEFAULT_BENCH_DIR.path_join(probe.scenario_name + ".md")
	probe.out_path = BootArgs.resolve_path(out)
	SaveManager.autosave_enabled = false
	add_child(probe)


## Reports [param message]; a scripted run then exits with code 1.
func _fail(message: String) -> void:
	push_error("%s %s" % [LOG, message])
	if args.is_scripted():
		_quit(1)


func _quit(code: int) -> void:
	if _quitting:
		return
	_quitting = true
	get_tree().quit(code)
