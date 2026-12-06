class_name BalanceRun
extends RefCounted
## The headless balance harness (TECH §10): builds a scenario's world, steps it
## directly (no real-time pacing, no rendering) for a number of game days, and
## samples every [MetricSource] at the end of each game hour.
## [codeblock]
## var run: BalanceRun = BalanceRun.execute(ScenarioLoader.load_named("empty"), 1)
## run.rows.size()                      # 24: one per game hour
## run.write_files("C:/.../out/balance", "20261206_120000")
## [/codeblock]
## [code]tools/balance.ps1 -Scenario <name> -Days <n>[/code] drives it through
## [code]--headless-run=<days>[/code] (see [code]src/app/boot.gd[/code]).

## The first CSV column: game hours since the run started (1, 2, ...).
const HOUR_COLUMN: String = "run_hour"

## Scenario name.
var scenario_name: String = ""
## Scenario seed.
var world_seed: int = 0
## Game days run.
var days: int = 0
## Metric column names (without [constant HOUR_COLUMN]).
var metric_columns: PackedStringArray = PackedStringArray()
## Metric values before the first hour, one per [member metric_columns].
var start_values: Array = []
## One row per game hour: [code][run_hour, metric values...][/code].
var rows: Array[Array] = []
## Scenario load errors and rejected commands. The run still happens when the
## world could be built (rejections), but [method is_ok] is false.
var errors: PackedStringArray = PackedStringArray()
## Ticks stepped by the run (after the scenario's own setup).
var ticks_run: int = 0
## Wall-clock microseconds spent stepping and sampling.
var wall_usec: int = 0
## "day D HH:MM" when the run started and ended.
var start_label: String = ""
## See [member start_label].
var end_label: String = ""
## [method SimWorld.state_hash] at the end: equal runs give equal hashes.
var final_hash: int = 0
## Paths written by [method write_files].
var csv_path: String = ""
## See [member csv_path].
var md_path: String = ""


## True when the scenario built cleanly and the run happened.
func is_ok() -> bool:
	return errors.is_empty() and rows.size() == days * GameClock.HOURS_PER_DAY


## Runs [param scenario] for [param p_days] game days. [param registry] defaults
## to [method MetricsRegistry.shared]; [param content] to the shared content.
static func execute(scenario: Scenario, p_days: int, registry: MetricsRegistry = null,
		content: ContentDB = null) -> BalanceRun:
	var run: BalanceRun = BalanceRun.new()
	run.scenario_name = scenario.name
	run.world_seed = scenario.world_seed
	run.days = maxi(p_days, 0)
	var setup: ScenarioRun = ScenarioRun.start(scenario, content)
	run.errors = setup.errors.duplicate()
	var world: SimWorld = setup.world
	if world == null:
		return run
	var reg: MetricsRegistry = registry if registry != null else MetricsRegistry.shared()
	run.metric_columns = reg.columns()
	run.start_values = reg.sample(world)
	run.start_label = _clock_label(world)
	var started: int = Time.get_ticks_usec()
	for hour: int in run.days * GameClock.HOURS_PER_DAY:
		for i: int in GameClock.TICKS_PER_HOUR:
			world.step()
		var row: Array = [hour + 1]
		row.append_array(reg.sample(world))
		run.rows.append(row)
	run.wall_usec = Time.get_ticks_usec() - started
	run.ticks_run = run.days * GameClock.TICKS_PER_DAY
	run.end_label = _clock_label(world)
	run.final_hash = world.state_hash()
	return run


## Every column of the CSV, [constant HOUR_COLUMN] first.
func columns() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray([HOUR_COLUMN])
	out.append_array(metric_columns)
	return out


## The CSV text: a header line, then one line per game hour. LF line ends.
func to_csv() -> String:
	var lines: PackedStringArray = PackedStringArray([",".join(columns())])
	for row: Array in rows:
		var cells: PackedStringArray = PackedStringArray()
		for value: Variant in row:
			cells.append(format_value(value))
		lines.append(",".join(cells))
	return "\n".join(lines) + "\n"


## The markdown summary: setup, speed, a start/end/min/max table per metric,
## the CONTENT §12 checks, and any problems.
func to_markdown(csv_name: String = "") -> String:
	var md: PackedStringArray = PackedStringArray()
	md.append("# Balance run: %s" % scenario_name)
	md.append("")
	md.append("- Scenario: `%s` (seed %d), %d game day(s) = %d hours, %d ticks"
			% [scenario_name, world_seed, days, rows.size(), ticks_run])
	md.append("- Game time: %s to %s" % [start_label, end_label])
	var seconds: float = wall_usec / 1000000.0
	var rate: float = ticks_run / seconds if seconds > 0.0 else 0.0
	md.append("- Wall time: %.2f s (%d ticks/s, %.0fx real time at 1x)"
			% [seconds, roundi(rate), rate / GameClock.TICKS_PER_REAL_SECOND])
	md.append("- Final state hash: %d" % final_hash)
	if not csv_name.is_empty():
		md.append("- Per-hour data: `%s`" % csv_name)
	md.append("")
	md.append("## Metrics")
	md.append("")
	md.append("| Metric | Start | End | Min | Max | Change |")
	md.append("|---|---:|---:|---:|---:|---:|")
	for c: int in metric_columns.size():
		md.append(_metric_line(c))
	md.append("")
	md.append("## Checks against CONTENT §12")
	md.append("")
	md.append("None registered yet. The pacing targets need the M1+ systems; tasks that add them register " +
			"metric sources (MetricSource) and add their checks here.")
	md.append("")
	md.append("## Problems")
	md.append("")
	if errors.is_empty():
		md.append("None.")
	else:
		for line: String in errors:
			md.append("- %s" % line)
	return "\n".join(md) + "\n"


## Writes [code]<scenario>_<stamp>.csv[/code] and [code].md[/code] into
## [param dir] (an absolute or [code]res://[/code] / [code]user://[/code] path),
## creating it. Sets [member csv_path] and [member md_path].
func write_files(dir: String, stamp: String) -> Error:
	var base_dir: String = ProjectSettings.globalize_path(dir) if dir.contains("://") else dir
	var err: Error = DirAccess.make_dir_recursive_absolute(base_dir)
	if err != OK and err != ERR_ALREADY_EXISTS:
		return err
	var base: String = "%s_%s" % [scenario_name, stamp]
	csv_path = base_dir.path_join(base + ".csv")
	md_path = base_dir.path_join(base + ".md")
	err = _write_text(csv_path, to_csv())
	if err != OK:
		return err
	return _write_text(md_path, to_markdown(csv_path.get_file()))


## A CSV cell: ints as they are, floats with up to 4 decimals, booleans as 1/0,
## anything else as quoted text.
static func format_value(value: Variant) -> String:
	match typeof(value):
		TYPE_INT:
			return str(value)
		TYPE_FLOAT:
			var f: float = value
			return String.num(f, 4)
		TYPE_BOOL:
			var b: bool = value
			return "1" if b else "0"
	return "\"%s\"" % str(value).replace("\"", "\"\"")


func _metric_line(c: int) -> String:
	var start: float = _number(start_values[c]) if c < start_values.size() else 0.0
	var lo: float = start
	var hi: float = start
	var last: float = start
	for row: Array in rows:
		var v: float = _number(row[c + 1])
		lo = minf(lo, v)
		hi = maxf(hi, v)
		last = v
	return "| %s | %s | %s | %s | %s | %s |" % [metric_columns[c], _fmt(start), _fmt(last), _fmt(lo), _fmt(hi),
			_fmt(last - start)]


static func _number(value: Variant) -> float:
	return DataRead.as_float(value, 0.0)


static func _fmt(f: float) -> String:
	if is_equal_approx(f, roundf(f)) and absf(f) < 1.0e15:
		return str(roundi(f))
	return String.num(f, 2)


static func _clock_label(world: SimWorld) -> String:
	return "day %d %s" % [world.clock.day(), world.clock.time_string()]


static func _write_text(path: String, text: String) -> Error:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(text)
	file.close()
	return OK
