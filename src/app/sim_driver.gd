extends Node
## Autoload [code]SimDriver[/code]: owns the [SimWorld] and runs it at the fixed
## 10 Hz tick, scaled by the game speed (TECH §2, §3.6).
##
## Views and UI use it like this:
## [codeblock]
## SimDriver.world                          # read sim state (never write it)
## SimDriver.push_command(cmd)              # the only way to change the sim
## SimDriver.alpha                          # 0..1 interpolation between ticks
## SimDriver.ticks_advanced.connect(_on_ticks)  # events after each tick batch
## SimDriver.set_speed(2.0); SimDriver.set_paused(true)
## SimDriver.fast_forward(1440.0, true)       # debug: jump a game day now (console ff)
## SimDriver.tick_stats.average_ms()        # how long recent ticks took (F3 overlay)
## [/codeblock]
## It processes before every other node ([member Node.process_priority] = -1000),
## so in a view's [code]_process[/code] the world and [member alpha] are already
## up to date for this frame. It keeps running while the scene tree is paused.
##
## Debug command-line arguments (after [code]--[/code]):
## [code]--sim-speed=<x>[/code] starts at that speed;
## [code]--sim-rate-probe=<seconds>[/code] measures game time against wall time
## for that long, logs the ratio and quits (see [code]src/debug/sim_rate_probe.gd[/code]).
## No [code]class_name[/code]: it would clash with the autoload name.

## Emitted once per frame in which ticks ran: [param ticks] is how many,
## [param events] are their events in order (each carries its [member SimEvent.tick]).
signal ticks_advanced(ticks: int, events: Array[SimEvent])
## Emitted when the speed or the pause state changes.
signal speed_changed(speed: float, paused: bool)
## Emitted when [member world] is replaced (new game, load, scenario).
signal world_changed(world: SimWorld)
## Emitted when the sim starts or stops dropping time because it can't keep up.
signal sim_behind_changed(behind: bool)

## Speeds offered to the player (pause is separate: [method set_paused]).
const PLAYER_SPEEDS: Array[float] = [1.0, 2.0, 4.0]
## Highest speed [method set_speed] accepts (debug console, TECH §10).
const MAX_SPEED: float = 64.0
## Seed of the world created at startup when nothing else set one. A new-game
## flow will pick seeds later.
const DEFAULT_SEED: int = 1
## Debug node added by [code]--sim-rate-probe=<seconds>[/code].
const RATE_PROBE_PATH: String = "res://src/debug/sim_rate_probe.gd"

## The running world. Replace it with [method set_world].
var world: SimWorld = null
## Real-time to tick conversion (cap, backlog, sim_behind).
var stepper: TickAccumulator = TickAccumulator.new()
## Wall-clock duration of the most recent ticks (F3 overlay, bench).
var tick_stats: TickStats = TickStats.new()
## Speed multiplier (1, 2, 4; up to [constant MAX_SPEED] for debugging).
var speed: float = 1.0
## True while paused. The speed is kept for when play resumes.
var paused: bool = false
## Interpolation factor between the last two ticks, 0..1 (TECH §5).
var alpha: float:
	get:
		return stepper.alpha()

var _was_behind: bool = false
# Set by [method fast_forward]: the next frame's delta includes the jump's own
# wall time, which must not be owed as ticks.
var _skip_next_delta: bool = false


func _ready() -> void:
	process_priority = -1000
	process_mode = Node.PROCESS_MODE_ALWAYS
	if world == null:
		set_world(NewGame.create_world(DEFAULT_SEED))
	_apply_debug_args(OS.get_cmdline_user_args())


func _process(delta: float) -> void:
	advance_frame(delta)


## Runs the ticks owed for [param real_delta] seconds of real time and emits
## [signal ticks_advanced] when any ran. Returns the number of ticks. Called from
## [code]_process[/code]; tests call it directly with injected deltas.
func advance_frame(real_delta: float) -> int:
	if world == null:
		return 0
	if _skip_next_delta:
		_skip_next_delta = false
		real_delta = 0.0
	var n: int = stepper.advance(real_delta, effective_speed())
	if stepper.sim_behind != _was_behind:
		_was_behind = stepper.sim_behind
		if _was_behind:
			print("[sim] sim_behind: dropping time (cap %d ticks/frame, %.1f ticks dropped this frame)"
					% [stepper.max_ticks_per_frame, stepper.dropped_last])
		else:
			print("[sim] sim_behind cleared (%.1f ticks dropped in total)" % stepper.dropped_total)
		sim_behind_changed.emit(_was_behind)
	if n == 0:
		return 0
	var batch: Array[SimEvent] = []
	for i: int in n:
		var started: int = Time.get_ticks_usec()
		world.step()
		tick_stats.add_usec(Time.get_ticks_usec() - started)
		batch.append_array(world.events.drain())
	ticks_advanced.emit(n, batch)
	return n


## Queues [param command] for the next tick. To show "can't do that" before
## pushing, call [code]command.validate(SimDriver.world)[/code]; the sim validates
## again when it applies the command.
func push_command(command: SimCommand) -> void:
	world.commands.push(command)


## Debug: advances the world by [param minutes] game minutes right now, inside
## this call ([SimAdvance]: [param coarse] uses the fast-forward path, otherwise
## every tick is stepped). Emits [signal ticks_advanced] once with all the events,
## and doesn't owe the jump's own wall time as ticks afterwards. Works while
## paused. Returns the number of ticks covered.
func fast_forward(minutes: float, coarse: bool = true) -> int:
	if world == null:
		return 0
	var batch: Array[SimEvent] = []
	var n: int = SimAdvance.run(world, minutes, coarse, batch)
	_skip_next_delta = true
	if n > 0:
		ticks_advanced.emit(n, batch)
	return n


## Sets the speed multiplier (clamped to 0..[constant MAX_SPEED]). 0 pauses.
func set_speed(multiplier: float) -> void:
	var clamped: float = clampf(multiplier, 0.0, MAX_SPEED)
	if is_zero_approx(clamped):
		set_paused(true)
		return
	speed = clamped
	paused = false
	speed_changed.emit(speed, paused)


## Pauses or resumes. The speed is kept.
func set_paused(value: bool) -> void:
	paused = value
	speed_changed.emit(speed, paused)


## Toggles the pause state.
func toggle_pause() -> void:
	set_paused(not paused)


## The speed actually applied: 0 while paused.
func effective_speed() -> float:
	return 0.0 if paused else speed


## True while the sim drops time because it can't keep up.
func is_behind() -> bool:
	return stepper.sim_behind


## Replaces the running world and forgets any owed time.
func set_world(new_world: SimWorld) -> void:
	world = new_world
	stepper.reset()
	_was_behind = false
	world_changed.emit(world)


func _apply_debug_args(args: PackedStringArray) -> void:
	for arg: String in args:
		if arg.begins_with("--sim-speed="):
			set_speed(arg.get_slice("=", 1).to_float())
		elif arg.begins_with("--sim-rate-probe="):
			# Loaded by path: the probe reads the SimDriver autoload, so a static
			# reference from here would make the two scripts depend on each other.
			var probe_script: GDScript = load(RATE_PROBE_PATH) as GDScript
			var probe: Node = probe_script.new()
			probe.set(&"duration_sec", arg.get_slice("=", 1).to_float())
			add_child(probe)
