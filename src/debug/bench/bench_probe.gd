class_name BenchProbe
extends Node
## Benchmark run (TECH §10): added by the [code]Boot[/code] autoload for
## [code]--bench=<seconds>[/code]. Waits [member warmup_seconds], then records
## every frame time and every sim tick time for [member duration_seconds],
## writes a [BenchReport] to [member out_path] and quits (exit code 0, or 1 when
## the report can't be written).
##
## The focus state is forced to ACTIVE for the run, so a window that loses focus
## (another app in front) is still measured without the background fps cap
## (TECH §6). [code]tools/bench.ps1[/code] drives it.

## Prefix of every line this node prints.
const LOG: String = "[bench]"

## Seconds to measure.
var duration_seconds: float = 10.0
## Seconds to wait before measuring.
var warmup_seconds: float = BootArgs.DEFAULT_BENCH_WARMUP
## Absolute path of the report.
var out_path: String = ""
## Scenario name for the report.
var scenario_name: String = "new_game"
## Problems found before the run (scenario errors), listed in the report.
var problems: PackedStringArray = PackedStringArray()

var _started_usec: int = 0
var _measuring: bool = false
var _measure_start_usec: int = 0
var _frames: TickStats = null
var _saved_tick_stats: TickStats = null
var _start_ticks_total: int = 0
var _start_dropped: float = 0.0
var _max_backlog: float = 0.0
var _start_label: String = ""
var _done: bool = false
var _render_gpu: PackedFloat64Array = PackedFloat64Array()
var _render_cpu: PackedFloat64Array = PackedFloat64Array()
var _viewports: Array[RID] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# After SimDriver (-1000), so this frame's ticks are already counted.
	process_priority = 1000
	FocusManager.force_state(FocusPolicy.State.ACTIVE)
	_started_usec = Time.get_ticks_usec()
	print("%s scenario '%s': %.1f s warm-up, then %.1f s measured at %sx -> %s"
			% [LOG, scenario_name, warmup_seconds, duration_seconds, SimDriver.speed, out_path])


func _process(delta: float) -> void:
	if _done:
		return
	var now: int = Time.get_ticks_usec()
	if not _measuring:
		if (now - _started_usec) / 1000000.0 >= warmup_seconds:
			_begin(now)
		return
	_frames.add_ms(delta * 1000.0)
	_sample_render()
	_max_backlog = maxf(_max_backlog, SimDriver.stepper.backlog())
	if (now - _measure_start_usec) / 1000000.0 >= duration_seconds:
		_finish(now)


func _begin(now: int) -> void:
	_measuring = true
	_measure_start_usec = now
	# Big enough to keep every sample of the run (ring buffers drop the oldest).
	var expected_ticks: int = ceili(duration_seconds * GameClock.TICKS_PER_REAL_SECOND * maxf(SimDriver.speed, 1.0))
	_frames = TickStats.new(ceili(duration_seconds * 2000.0) + 1000)
	_saved_tick_stats = SimDriver.tick_stats
	SimDriver.tick_stats = TickStats.new(expected_ticks * 2 + 1000)
	_start_ticks_total = SimDriver.stepper.ticks_total
	_start_dropped = SimDriver.stepper.dropped_total
	_start_label = _clock_label(SimDriver.world)
	_watch_viewports()
	print("%s measuring" % LOG)


func _finish(now: int) -> void:
	_done = true
	var report: BenchReport = BenchReport.new()
	report.scenario_name = scenario_name
	report.world_seed = SimDriver.world.world_seed
	report.seconds = (now - _measure_start_usec) / 1000000.0
	report.warmup_seconds = warmup_seconds
	report.speed = SimDriver.speed
	report.headless = DisplayServer.get_name() == "headless"
	report.window_size = Vector2i(get_viewport().get_visible_rect().size)
	report.renderer = "%s, %s" % [ProjectSettings.get_setting("rendering/renderer/rendering_method", ""),
			RenderingServer.get_video_adapter_name()]
	report.engine_version = str(Engine.get_version_info().get("string", ""))
	report.focus = "%s (forced for the run)" % FocusPolicy.state_name(FocusManager.state)
	report.date = Time.get_datetime_string_from_system(false, true)
	report.frame_ms = _frames.samples()
	report.tick_ms = SimDriver.tick_stats.samples()
	report.render_gpu_ms = _render_gpu
	report.render_cpu_ms = _render_cpu
	report.ticks_run = SimDriver.stepper.ticks_total - _start_ticks_total
	report.ticks_dropped = SimDriver.stepper.dropped_total - _start_dropped
	report.max_backlog = _max_backlog
	report.start_label = _start_label
	report.end_label = _clock_label(SimDriver.world)
	report.capture_world(SimDriver.world)
	report.memory_mb = OS.get_static_memory_usage() / 1048576.0
	report.problems = problems
	SimDriver.tick_stats = _saved_tick_stats
	FocusManager.clear_forced_state()
	var err: Error = report.write(out_path)
	if err != OK:
		push_error("%s can't write %s: %s" % [LOG, out_path, error_string(err)])
		get_tree().quit(1)
		return
	print("%s %d frames, fps %.1f (1%% low %.1f); %d ticks, tick %.4f ms avg, %.4f ms p99"
			% [LOG, report.frame_ms.size(), report.fps_average(), report.fps_low(), report.ticks_run,
			TickStats.average(report.tick_ms), TickStats.percentile(report.tick_ms, 99.0)])
	print("%s report: %s" % [LOG, out_path])
	get_tree().quit(0)


## Turns on render-time measurement for the root viewport and every SubViewport
## (the pixel layer renders the world in one).
func _watch_viewports() -> void:
	_viewports.clear()
	if DisplayServer.get_name() == "headless":
		return
	var root: Viewport = get_tree().root
	_viewports.append(root.get_viewport_rid())
	for n: Node in root.find_children("*", "SubViewport", true, false):
		_viewports.append((n as SubViewport).get_viewport_rid())
	for rid: RID in _viewports:
		RenderingServer.viewport_set_measure_render_time(rid, true)


## Adds this frame's render time (CPU and GPU, all watched viewports).
func _sample_render() -> void:
	if _viewports.is_empty():
		return
	var gpu: float = 0.0
	var cpu: float = 0.0
	for rid: RID in _viewports:
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid)
	_render_gpu.append(gpu)
	_render_cpu.append(cpu)


static func _clock_label(world: SimWorld) -> String:
	return "day %d %s" % [world.clock.day(), world.clock.time_string()]
