class_name DriverConsoleContext
extends ConsoleContext
## The in-game [ConsoleContext]: every call goes to the [code]SimDriver[/code]
## autoload, so the console acts on the running world, its real speed and its
## command queue. Used by the [code]DebugTools[/code] autoload.


## See [method ConsoleContext.get_world].
func get_world() -> SimWorld:
	return SimDriver.world


## See [method ConsoleContext.push_command].
func push_command(command: SimCommand) -> void:
	SimDriver.push_command(command)


## See [method ConsoleContext.get_speed].
func get_speed() -> float:
	return SimDriver.speed


## See [method ConsoleContext.is_paused].
func is_paused() -> bool:
	return SimDriver.paused


## See [method ConsoleContext.set_speed].
func set_speed(multiplier: float) -> void:
	SimDriver.set_speed(clampf(multiplier, 0.0, max_speed()))


## The smaller of the console limit and [code]SimDriver.MAX_SPEED[/code].
func max_speed() -> float:
	return minf(MAX_DEBUG_SPEED, SimDriver.MAX_SPEED)


## See [method ConsoleContext.fast_forward]. Uses [code]SimDriver.fast_forward[/code],
## which also hands the events to the views.
func fast_forward(minutes: float, coarse: bool) -> int:
	return SimDriver.fast_forward(minutes, coarse)
