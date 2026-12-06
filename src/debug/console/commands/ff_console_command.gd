class_name FfConsoleCommand
extends ConsoleCommand
## [code]ff <dur>[/code] simulates [code]<dur>[/code] of game time right away
## (TECH §10), for example [code]ff 1d[/code], [code]ff 6h[/code],
## [code]ff 1d6h30m[/code]. By default it uses the fast-forward path (TECH §7,
## 30-minute coarse steps); [code]ff <dur> live[/code] steps every tick instead,
## exactly as real-time play would. See [SimAdvance].

## The optional second word that selects tick-by-tick stepping.
const LIVE_WORD: String = "live"


## See [method ConsoleCommand.command_name].
func command_name() -> String:
	return "ff"


## See [method ConsoleCommand.usage].
func usage() -> String:
	return "ff <dur> [live]"


## See [method ConsoleCommand.summary].
func summary() -> String:
	return "Simulate game time now: 1d, 6h, 90m, 1d6h (live = every tick)."


## See [method ConsoleCommand.details].
func details() -> String:
	return super.details() + "\n  Default: fast-forward path (30-minute steps through each system's" \
			+ " fast_forward, TECH 7).\n  'live': steps every tick, as real-time play does." \
			+ "\n  A bare number is game minutes."


## See [method ConsoleCommand.run].
func run(ctx: ConsoleContext, args: PackedStringArray) -> ConsoleReply:
	if args.is_empty() or args.size() > 2:
		return usage_error()
	var minutes: float = ConsoleArgs.parse_duration(args[0])
	if minutes <= 0.0:
		return usage_error("Can't read the duration '%s'." % args[0])
	var coarse: bool = true
	if args.size() == 2:
		if args[1].to_lower() != LIVE_WORD:
			return usage_error()
		coarse = false
	var started: int = Time.get_ticks_usec()
	var ticks: int = ctx.fast_forward(minutes, coarse)
	var ms: float = (Time.get_ticks_usec() - started) / 1000.0
	var how: String = "%d coarse steps" % SimAdvance.coarse_steps(minutes) if coarse else "live"
	var clock: GameClock = ctx.get_world().clock
	return ConsoleReply.ok("ff %s: %d ticks (%s) in %.1f ms; now day %d %s"
			% [ConsoleArgs.format_duration(minutes), ticks, how, ms, clock.day(), clock.time_string()])
