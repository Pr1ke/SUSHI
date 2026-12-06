class_name DebugSetTimeCommand
extends SimCommand
## Debug only: moves the clock forward to a time of day without simulating the
## time in between (the console's [code]time <hh:mm>[/code], TECH §10), like a
## scenario's [code]time[/code] and the [code]--time[/code] argument. It goes to
## the next day when that time has already passed today, and does nothing when the
## clock already reads that minute.
## [codeblock]
## SimDriver.push_command(DebugSetTimeCommand.new(17, 30))
## [/codeblock]
## Skipped hours push no [code]hour_started[/code] / [code]day_started[/code]
## events: nothing was simulated. Pushes [constant EVENT_TIME_SET] with
## [code]{"skipped_ticks", "day", "time"}[/code].

## Pushed after the clock moved.
const EVENT_TIME_SET: StringName = &"debug_time_set"

## Target hour, 0..23.
var hour: int = 0
## Target minute, 0..59.
var minute: int = 0


## A command moving the clock to [param p_hour]:[param p_minute].
func _init(p_hour: int = 0, p_minute: int = 0) -> void:
	hour = p_hour
	minute = p_minute


## See [method SimCommand.type_id].
func type_id() -> StringName:
	return &"debug_set_time"


## See [method SimCommand.validate].
func validate(_world: SimWorld) -> String:
	if hour < 0 or hour >= GameClock.HOURS_PER_DAY or minute < 0 or minute >= 60:
		return "Expected a time between 00:00 and 23:59"
	return ""


## See [method SimCommand.apply].
func apply(world: SimWorld) -> void:
	var clock: GameClock = world.clock
	if clock.hour() == hour and clock.minute() == minute:
		return
	var skipped: int = clock.skip_to_time_of_day(hour, minute)
	world.events.push(EVENT_TIME_SET, EntityStore.NONE,
			{"skipped_ticks": skipped, "day": clock.day(), "time": clock.time_string()})


## See [method SimCommand.args_to_dict].
func args_to_dict() -> Dictionary:
	return {"hour": hour, "minute": minute}


## See [method SimCommand.args_from_dict].
func args_from_dict(args: Dictionary) -> void:
	hour = DataRead.as_int(args.get("hour"))
	minute = DataRead.as_int(args.get("minute"))
