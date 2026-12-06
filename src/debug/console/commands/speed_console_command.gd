class_name SpeedConsoleCommand
extends ConsoleCommand
## [code]speed[/code] shows the game speed; [code]speed <n>[/code] sets it
## (up to 64× in debug builds, TECH §10; 0 pauses). Speed is not sim state, so
## this needs no [SimCommand].


## See [method ConsoleCommand.command_name].
func command_name() -> String:
	return "speed"


## See [method ConsoleCommand.usage].
func usage() -> String:
	return "speed [<n>]"


## See [method ConsoleCommand.summary].
func summary() -> String:
	return "Show or set the game speed (0 pauses, up to 64)."


## See [method ConsoleCommand.run].
func run(ctx: ConsoleContext, args: PackedStringArray) -> ConsoleReply:
	if args.is_empty():
		return ConsoleReply.ok(describe(ctx))
	if args.size() != 1 or not ConsoleArgs.is_number(args[0]):
		return usage_error()
	var value: float = args[0].to_float()
	if value < 0.0 or value > ctx.max_speed():
		return usage_error("Speed must be between 0 and %s." % _num(ctx.max_speed()))
	ctx.set_speed(value)
	return ConsoleReply.ok(describe(ctx))


## "speed 16x" or "speed 4x (paused)".
static func describe(ctx: ConsoleContext) -> String:
	return "speed %sx%s" % [_num(ctx.get_speed()), " (paused)" if ctx.is_paused() else ""]


static func _num(value: float) -> String:
	return str(roundi(value)) if is_equal_approx(value, roundf(value)) else "%.2f" % value
