class_name BenchReport
extends RefCounted
## The result of one benchmark run (TECH §10, §11) and its markdown form. Pure:
## [BenchProbe] fills the fields from a running game; tests fill them by hand.
## [codeblock]
## var report: BenchReport = BenchReport.new()
## report.scenario_name = "empty"
## report.frame_ms = frames.samples()       # one entry per measured frame
## report.tick_ms = SimDriver.tick_stats.samples()
## report.write("C:/.../out/bench/empty.md")
## [/codeblock]
## The TECH §11 budgets are listed for comparison only: they apply to the
## [code]late_game[/code] scenario at 1× on a GTX 1060-class GPU at 1080p.

## TECH §11: average sim tick in late game at 1×, in ms.
const BUDGET_TICK_AVG_MS: float = 4.0
## TECH §11: p99 sim tick in late game at 1×, in ms.
const BUDGET_TICK_P99_MS: float = 10.0
## TECH §11: active fps at 1080p.
const BUDGET_FPS: float = 60.0
## Slack on the fps budget: a vsync-capped 60 Hz run averages 59.9x, which is on budget.
const FPS_TOLERANCE: float = 0.5

## Scenario name ("new_game" when none was given).
var scenario_name: String = ""
## World seed.
var world_seed: int = 0
## Measured wall-clock seconds (after the warm-up).
var seconds: float = 0.0
## Warm-up seconds before measuring.
var warmup_seconds: float = 0.0
## Game speed during the run.
var speed: float = 1.0
## True for a headless run (no rendering: fps is not meaningful).
var headless: bool = false
## Viewport size in pixels.
var window_size: Vector2i = Vector2i.ZERO
## Rendering method and GPU, for example "forward_plus, NVIDIA GeForce RTX 3080".
var renderer: String = ""
## Engine version string.
var engine_version: String = ""
## Focus state during the run, for example "ACTIVE (forced)".
var focus: String = ""
## Local date and time of the run.
var date: String = ""
## Duration of every measured frame, in ms.
var frame_ms: PackedFloat64Array = PackedFloat64Array()
## Render time of every measured frame, all viewports summed, in ms (from
## RenderingServer.viewport_get_measured_render_time_*). Empty when headless.
var render_gpu_ms: PackedFloat64Array = PackedFloat64Array()
## See [member render_gpu_ms]; the CPU side of rendering.
var render_cpu_ms: PackedFloat64Array = PackedFloat64Array()
## Duration of every measured sim tick, in ms.
var tick_ms: PackedFloat64Array = PackedFloat64Array()
## Ticks run while measuring.
var ticks_run: int = 0
## Ticks dropped while measuring (sim_behind).
var ticks_dropped: float = 0.0
## Largest tick backlog seen in a frame.
var max_backlog: float = 0.0
## "day D HH:MM" at the start and end of the measurement.
var start_label: String = ""
## See [member start_label].
var end_label: String = ""
## Live entities per kind at the end.
var entity_counts: Dictionary[StringName, int] = {}
## Placed structures per map at the end.
var structure_counts: Dictionary[StringName, int] = {}
## Static memory in use at the end, in MB.
var memory_mb: float = 0.0
## Problems to list (scenario errors, write errors).
var problems: PackedStringArray = PackedStringArray()


## Frames per second over the measurement (frames / seconds).
func fps_average() -> float:
	return frame_ms.size() / seconds if seconds > 0.0 else 0.0


## The "1% low" fps: 1000 / the 99th-percentile frame time.
func fps_low() -> float:
	var p99: float = TickStats.percentile(frame_ms, 99.0)
	return 1000.0 / p99 if p99 > 0.0 else 0.0


## Sim ticks per real second while measuring.
func ticks_per_second() -> float:
	return ticks_run / seconds if seconds > 0.0 else 0.0


## Total live entities.
func entity_total() -> int:
	var total: int = 0
	for kind: StringName in entity_counts:
		total += entity_counts[kind]
	return total


## The report as markdown.
func to_markdown() -> String:
	var md: PackedStringArray = PackedStringArray()
	md.append("# Bench: %s" % scenario_name)
	md.append("")
	md.append("- Scenario: `%s` (seed %d), speed %sx" % [scenario_name, world_seed, _num(speed)])
	md.append("- Measured %.1f s after a %.1f s warm-up, %s" % [seconds, warmup_seconds, date])
	md.append("- Window: %s, %s" % ["headless (no rendering)" if headless else "%d x %d" % [window_size.x, window_size.y],
			renderer])
	md.append("- Focus: %s; Godot %s" % [focus, engine_version])
	md.append("- Game time: %s to %s" % [start_label, end_label])
	md.append("")
	md.append("## Frames")
	md.append("")
	if headless:
		md.append("Headless run: frames are not rendered, so fps says nothing about the GPU.")
		md.append("")
	md.append("| Measure | Value |")
	md.append("|---|---:|")
	md.append("| Frames | %d |" % frame_ms.size())
	md.append("| fps (average) | %.1f |" % fps_average())
	md.append("| fps (1%% low) | %.1f |" % fps_low())
	md.append("| Frame ms (average) | %.2f |" % TickStats.average(frame_ms))
	md.append("| Frame ms (p99) | %.2f |" % TickStats.percentile(frame_ms, 99.0))
	md.append("| Frame ms (max) | %.2f |" % TickStats.percentile(frame_ms, 100.0))
	if not render_gpu_ms.is_empty():
		md.append("| Render GPU ms (average) | %.3f |" % TickStats.average(render_gpu_ms))
		md.append("| Render GPU ms (p99) | %.3f |" % TickStats.percentile(render_gpu_ms, 99.0))
		md.append("| Render CPU ms (average) | %.3f |" % TickStats.average(render_cpu_ms))
		md.append("| Render CPU ms (p99) | %.3f |" % TickStats.percentile(render_cpu_ms, 99.0))
	md.append("")
	md.append("## Sim ticks")
	md.append("")
	md.append("| Measure | Value |")
	md.append("|---|---:|")
	md.append("| Ticks run | %d (%.1f per s) |" % [ticks_run, ticks_per_second()])
	md.append("| Tick ms (average) | %.4f |" % TickStats.average(tick_ms))
	md.append("| Tick ms (p50) | %.4f |" % TickStats.percentile(tick_ms, 50.0))
	md.append("| Tick ms (p99) | %.4f |" % TickStats.percentile(tick_ms, 99.0))
	md.append("| Tick ms (max) | %.4f |" % TickStats.percentile(tick_ms, 100.0))
	md.append("| Ticks dropped (sim_behind) | %.1f |" % ticks_dropped)
	md.append("| Max backlog (ticks) | %.1f |" % max_backlog)
	md.append("")
	md.append("## Against TECH §11 budgets")
	md.append("")
	md.append("For reference only: the budgets apply to `late_game` at 1x on a GTX 1060-class GPU at 1080p.")
	md.append("")
	md.append("| Budget | Target | Measured | |")
	md.append("|---|---:|---:|---|")
	var tick_avg: float = TickStats.average(tick_ms)
	var tick_p99: float = TickStats.percentile(tick_ms, 99.0)
	md.append("| Tick average | <= %.0f ms | %.4f ms | %s |" % [BUDGET_TICK_AVG_MS, tick_avg,
			_verdict(tick_avg <= BUDGET_TICK_AVG_MS)])
	md.append("| Tick p99 | <= %.0f ms | %.4f ms | %s |" % [BUDGET_TICK_P99_MS, tick_p99,
			_verdict(tick_p99 <= BUDGET_TICK_P99_MS)])
	if headless:
		md.append("| Active fps | >= %.0f | n/a (headless) | |" % BUDGET_FPS)
	else:
		md.append("| Active fps | >= %.0f | %.1f | %s |" % [BUDGET_FPS, fps_average(), _verdict(fps_average() >= BUDGET_FPS - FPS_TOLERANCE)])
	md.append("")
	md.append("## World")
	md.append("")
	md.append("- Entities: %d; static memory %.1f MB" % [entity_total(), memory_mb])
	md.append("")
	md.append("| Kind | Count |")
	md.append("|---|---:|")
	for kind: StringName in _sorted(entity_counts):
		md.append("| %s | %d |" % [kind, entity_counts[kind]])
	md.append("")
	md.append("| Map | Structures |")
	md.append("|---|---:|")
	for map_id: StringName in _sorted(structure_counts):
		md.append("| %s | %d |" % [map_id, structure_counts[map_id]])
	md.append("")
	md.append("## Problems")
	md.append("")
	if problems.is_empty():
		md.append("None.")
	for line: String in problems:
		md.append("- %s" % line)
	return "\n".join(md) + "\n"


## Writes [method to_markdown] to [param path] (absolute, or res:// / user://),
## creating its folder.
func write(path: String) -> Error:
	var file_path: String = ProjectSettings.globalize_path(path) if path.contains("://") else path
	var err: Error = DirAccess.make_dir_recursive_absolute(file_path.get_base_dir())
	if err != OK and err != ERR_ALREADY_EXISTS:
		return err
	var file: FileAccess = FileAccess.open(file_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(to_markdown())
	file.close()
	return OK


## Counts per kind and per map of [param world], copied into this report.
func capture_world(world: SimWorld) -> void:
	entity_counts.clear()
	for kind: StringName in world.entities.kinds():
		entity_counts[kind] = world.entities.count_of_kind(kind)
	structure_counts.clear()
	for map_id: StringName in world.map_ids():
		structure_counts[map_id] = world.map(map_id).structure_count()


static func _verdict(ok: bool) -> String:
	return "within" if ok else "OVER"


static func _sorted(counts: Dictionary[StringName, int]) -> Array[StringName]:
	var names: Array[String] = []
	for key: StringName in counts:
		names.append(String(key))
	names.sort()
	var out: Array[StringName] = []
	for n: String in names:
		out.append(StringName(n))
	return out


static func _num(value: float) -> String:
	return str(roundi(value)) if is_equal_approx(value, roundf(value)) else "%.2f" % value
