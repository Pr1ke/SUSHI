class_name BootArgs
extends RefCounted
## The game's own command-line arguments (the ones after [code]--[/code]),
## parsed and checked in one place (TECH §10). The [code]Boot[/code] autoload
## acts on them.
## [codeblock]
## godot --path . -- --scenario=style_frame --camera=tank --time=17:30 --shot=out/screens/a.png --quit
## godot --headless --path . -- --scenario=empty --headless-run=1
## [/codeblock]
## - [code]--scenario=<name>[/code]: build [code]scenarios/<name>.json[/code]
##   (or a path ending in .json) and run it instead of a new game.
## - [code]--camera=<preset>[/code]: one of the scenario's camera presets
##   (default: its [code]default_camera[/code]).
## - [code]--time=HH:MM[/code]: after setup, move the clock forward to that time
##   of day (no simulation in between, like the console's [code]time[/code]).
## - [code]--shot=<png>[/code], [code]--shot-delay-frames=<n>[/code]: a
##   screenshot, taken by the [code]ShotCapture[/code] autoload (M0-06).
## - [code]--warmup-ticks=<n>[/code]: after the scenario is built, simulate
##   [code]n[/code] more ticks before the game starts (screenshots: things look
##   alive). Runs before [code]--time[/code], so the clock still shows that time.
## - [code]--quit[/code]: exit after the screenshot, or right after setup when
##   there is no [code]--shot[/code] (exit code 1 on any problem).
## - [code]--headless-run=<days>[/code]: balance run ([BalanceRun]) of the
##   scenario ([code]empty[/code] when none is given), then exit.
##   [code]--balance-out=<dir>[/code] (default [code]out/balance[/code]) and
##   [code]--balance-stamp=<text>[/code] (default: the local date and time)
##   name the output files [code]<dir>/<scenario>_<stamp>.csv[/code] and [code].md[/code].
## - [code]--bench=<seconds>[/code]: benchmark ([BenchProbe]): after
##   [code]--bench-warmup=<seconds>[/code] (default [constant DEFAULT_BENCH_WARMUP]),
##   measure frames and ticks for that long, write the report to
##   [code]--bench-out=<file.md>[/code] (default [code]out/bench/<scenario>.md[/code])
##   and exit. Combine with [code]--sim-speed=<x>[/code] for other speeds.
## Other arguments ([code]--sim-speed[/code], [code]--cam-*[/code],
## [code]--no-autosave[/code]...) belong to other nodes and are ignored here.

## Default folder of balance output, relative to the project folder.
const DEFAULT_BALANCE_OUT: String = "out/balance"
## Default folder of bench reports, relative to the project folder.
const DEFAULT_BENCH_DIR: String = "out/bench"
## Default bench warm-up in seconds (shaders compile, caches fill).
const DEFAULT_BENCH_WARMUP: float = 2.0

## Scenario name or .json path; empty for a normal new game.
var scenario: String = ""
## Camera preset name; empty for the scenario's default.
var camera: String = ""
## (hour, minute) from [code]--time[/code], or (-1, -1).
var time: Vector2i = Vector2i(-1, -1)
## Screenshot path from [code]--shot[/code], or empty.
var shot: String = ""
## True with [code]--quit[/code].
var quit: bool = false
## Ticks to simulate after setup ([code]--warmup-ticks[/code]); 0 = none.
var warmup_ticks: int = 0
## Game days of a balance run; 0 when [code]--headless-run[/code] is absent.
var headless_days: int = 0
## True when [code]--headless-run[/code] was given, even with a bad value.
var headless_requested: bool = false
## Balance output folder.
var balance_out: String = DEFAULT_BALANCE_OUT
## Balance output file stamp; empty means "now".
var balance_stamp: String = ""
## Seconds to measure in a bench run; 0 when [code]--bench[/code] is absent.
var bench_seconds: float = 0.0
## True when [code]--bench[/code] was given, even with a bad value.
var bench_requested: bool = false
## Seconds of warm-up before a bench measures.
var bench_warmup: float = DEFAULT_BENCH_WARMUP
## Bench report path; empty means [code]out/bench/<scenario>.md[/code].
var bench_out: String = ""
## One line per bad argument.
var errors: PackedStringArray = PackedStringArray()


## Parses [param args] (normally [code]OS.get_cmdline_user_args()[/code]).
static func parse(args: PackedStringArray) -> BootArgs:
	var b: BootArgs = BootArgs.new()
	for arg: String in args:
		if arg == "--quit":
			b.quit = true
			continue
		if not arg.begins_with("--") or not arg.contains("="):
			continue
		var key: String = arg.substr(2, arg.find("=") - 2)
		var value: String = arg.substr(arg.find("=") + 1)
		match key:
			"scenario":
				b.scenario = value.strip_edges()
				if b.scenario.is_empty():
					b.errors.append("--scenario: expected a scenario name such as \"empty\"")
			"camera":
				b.camera = value.strip_edges()
			"time":
				b.time = Scenario.parse_time(value)
				if b.time.x < 0:
					b.errors.append("--time: expected HH:MM between 00:00 and 23:59, got \"%s\"" % value)
			"shot":
				b.shot = value
			"warmup-ticks":
				if not value.is_valid_int() or value.to_int() < 0:
					b.errors.append("--warmup-ticks: expected a whole number of ticks >= 0, got \"%s\"" % value)
				else:
					b.warmup_ticks = value.to_int()
			"headless-run":
				b.headless_requested = true
				if not value.is_valid_int() or value.to_int() < 1:
					b.errors.append("--headless-run: expected a whole number of game days >= 1, got \"%s\"" % value)
				else:
					b.headless_days = value.to_int()
			"balance-out":
				b.balance_out = value
			"balance-stamp":
				b.balance_stamp = value
			"bench":
				b.bench_requested = true
				if not value.is_valid_float() or value.to_float() <= 0.0:
					b.errors.append("--bench: expected a number of seconds > 0, got \"%s\"" % value)
				else:
					b.bench_seconds = value.to_float()
			"bench-warmup":
				if not value.is_valid_float() or value.to_float() < 0.0:
					b.errors.append("--bench-warmup: expected a number of seconds >= 0, got \"%s\"" % value)
				else:
					b.bench_warmup = value.to_float()
			"bench-out":
				b.bench_out = value
	if not b.camera.is_empty() and b.scenario.is_empty() and b.headless_days == 0:
		b.errors.append("--camera=%s: camera presets come from a scenario; add --scenario=<name>" % b.camera)
	return b


## True when this is a scripted run that must exit with code 1 on a problem
## ([code]--quit[/code], [code]--shot[/code], [code]--headless-run[/code] or [code]--bench[/code]).
func is_scripted() -> bool:
	return quit or not shot.is_empty() or headless_requested or bench_requested


## True when [code]--time[/code] was given.
func has_time() -> bool:
	return time.x >= 0


## Turns a user-supplied path into an absolute file path: [code]res://[/code]
## and [code]user://[/code] are globalized, relative paths are taken from the
## project folder.
static func resolve_path(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return ProjectSettings.globalize_path(path)
	if path.is_absolute_path():
		return path
	return ProjectSettings.globalize_path("res://").path_join(path).simplify_path()
