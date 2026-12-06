class_name ConsoleContext
extends RefCounted
## What a [ConsoleCommand] can reach: the world (read only), the command queue,
## the game speed and the debug fast-forward.
##
## This base class works on a plain [SimWorld] with its own speed setting, which
## is what tests and headless tools use:
## [codeblock]
## var ctx: ConsoleContext = ConsoleContext.new(NewGame.create_world(1))
## ConsoleRegistry.shared().execute("coins 500", ctx)
## ctx.get_world().step()   # the queued command applies on the next tick
## [/codeblock]
## In the game, [DriverConsoleContext] forwards the same calls to the
## [code]SimDriver[/code] autoload.

## Highest speed the console accepts (TECH §10: up to 64× in debug builds).
const MAX_DEBUG_SPEED: float = 64.0

## The registry running the command (set by [method ConsoleRegistry.execute]),
## so commands like [code]help[/code] can list the others.
var registry: ConsoleRegistry = null

var _world: SimWorld = null
var _speed: float = 1.0
var _paused: bool = false


## A context for [param world].
func _init(world: SimWorld = null) -> void:
	_world = world


## The world. Read it; change it only through [method push_command].
func get_world() -> SimWorld:
	return _world


## Queues [param command] for the next tick.
func push_command(command: SimCommand) -> void:
	_world.commands.push(command)


## The speed multiplier (kept while paused).
func get_speed() -> float:
	return _speed


## True while paused.
func is_paused() -> bool:
	return _paused


## Sets the speed; 0 pauses (keeping the old speed), anything else resumes.
func set_speed(multiplier: float) -> void:
	if is_zero_approx(multiplier):
		_paused = true
		return
	_speed = clampf(multiplier, 0.0, max_speed())
	_paused = false


## Highest speed [method set_speed] accepts.
func max_speed() -> float:
	return MAX_DEBUG_SPEED


## Advances the world by [param minutes] game minutes right away ([SimAdvance]).
## Returns the ticks covered.
func fast_forward(minutes: float, coarse: bool) -> int:
	var events: Array[SimEvent] = []
	return SimAdvance.run(_world, minutes, coarse, events)
