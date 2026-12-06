class_name TimeConsoleCommand
extends ConsoleCommand
## [code]time[/code] shows the game date and time; [code]time <hh:mm>[/code]
## moves the clock forward to that time of day without simulating in between
## (a [DebugSetTimeCommand], applied on the next tick). Use [code]ff[/code] to
## simulate the time instead.


## See [method ConsoleCommand.command_name].
func command_name() -> String:
	return "time"


## See [method ConsoleCommand.usage].
func usage() -> String:
	return "time [<hh:mm>]"


## See [method ConsoleCommand.summary].
func summary() -> String:
	return "Show the time, or skip the clock to hh:mm (no simulation)."


## See [method ConsoleCommand.details].
func details() -> String:
	return super.details() + "\n  The clock only moves forward: a time already past today means tomorrow." \
			+ "\n  Nothing is simulated in between; 'ff <dur>' simulates."


## See [method ConsoleCommand.run].
func run(ctx: ConsoleContext, args: PackedStringArray) -> ConsoleReply:
	var clock: GameClock = ctx.get_world().clock
	if args.is_empty():
		return ConsoleReply.ok(describe(clock))
	if args.size() != 1:
		return usage_error()
	var hm: Vector2i = ConsoleArgs.parse_time(args[0])
	if hm.x < 0:
		return usage_error("Expected HH:MM between 00:00 and 23:59, got '%s'." % args[0])
	ctx.push_command(DebugSetTimeCommand.new(hm.x, hm.y))
	var when: String = "applies when the game resumes" if ctx.is_paused() else "applies on the next tick"
	return ConsoleReply.ok("time: %s -> %s (%s)" % [clock.time_string(), Scenario.format_time(hm), when])


## "day 3 (spring, weekday 2) 17:30, tick 12345" for [param clock].
static func describe(clock: GameClock) -> String:
	return "day %d (%s, weekday %d) %s, year %d" % [clock.day(), clock.season_id(), clock.weekday(),
			clock.time_string(), clock.year()]
