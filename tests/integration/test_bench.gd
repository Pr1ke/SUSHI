extends GutTest
## M0-11: the bench arguments (BootArgs) and the bench report writer (BenchReport).

const OUT_DIR: String = "user://test_bench"


func _parse(args: Array[String]) -> BootArgs:
	return BootArgs.parse(PackedStringArray(args))


func _report() -> BenchReport:
	var r: BenchReport = BenchReport.new()
	r.scenario_name = "empty"
	r.world_seed = 1
	r.seconds = 2.0
	r.warmup_seconds = 1.0
	r.speed = 4.0
	r.window_size = Vector2i(1920, 1080)
	r.renderer = "forward_plus, Test GPU"
	r.engine_version = "4.7.2"
	r.focus = "ACTIVE (forced for the run)"
	r.date = "2026-12-06 12:00:00"
	var frames: PackedFloat64Array = PackedFloat64Array()
	for i: int in 120:
		frames.append(16.0 if i < 118 else 40.0)   # 120 frames in 2 s, two slow
	r.frame_ms = frames
	var ticks: PackedFloat64Array = PackedFloat64Array()
	for i: int in 80:
		ticks.append(0.5 if i < 79 else 12.0)
	r.tick_ms = ticks
	r.ticks_run = 80
	r.start_label = "day 1 06:00"
	r.end_label = "day 1 06:10"
	r.capture_world(NewGame.create_world(1))
	r.memory_mb = 98.5
	return r


func test_bench_arguments() -> void:
	var b: BootArgs = _parse(["--scenario=empty", "--bench=10", "--bench-warmup=0.5", "--bench-out=out/x.md"])
	assert_eq(b.errors, PackedStringArray())
	assert_eq(b.bench_seconds, 10.0)
	assert_eq(b.bench_warmup, 0.5)
	assert_eq(b.bench_out, "out/x.md")
	assert_true(b.is_scripted(), "a bench run exits 1 on problems")
	var defaults: BootArgs = _parse(["--bench=3"])
	assert_eq(defaults.bench_warmup, BootArgs.DEFAULT_BENCH_WARMUP)
	assert_eq(defaults.bench_out, "")
	for bad: String in ["--bench=0", "--bench=soon", "--bench-warmup=-1"]:
		var with_bad: BootArgs = _parse([bad])
		assert_eq(with_bad.errors.size(), 1, bad)
	assert_true(_parse(["--bench=x"]).is_scripted(), "even a bad --bench is scripted")


func test_report_numbers() -> void:
	var r: BenchReport = _report()
	assert_almost_eq(r.fps_average(), 60.0, 0.001)
	assert_almost_eq(r.fps_low(), 1000.0 / 40.0, 0.001, "1% low is the p99 frame")
	assert_almost_eq(r.ticks_per_second(), 40.0, 0.001)
	assert_eq(r.entity_total(), NewGame.create_world(1).entities.count())
	assert_true(r.structure_counts.has(&"farm"))


func test_markdown_lists_every_measure() -> void:
	var md: String = _report().to_markdown()
	for part: String in ["# Bench: empty", "`empty` (seed 1), speed 4x", "1920 x 1080", "Test GPU",
			"ACTIVE (forced for the run)", "| Frames | 120 |", "| fps (average) | 60.0 |",
			"| fps (1% low) | 25.0 |", "| Frame ms (max) | 40.00 |", "| Ticks run | 80 (40.0 per s) |",
			"| Tick ms (p50) | 0.5000 |", "| Tick ms (max) | 12.0000 |",
			"| Tick average | <= 4 ms |", "| Tick p99 | <= 10 ms | 12.0000 ms | OVER |",
			"| Active fps | >= 60 | 60.0 | within |", "| farm |", "static memory 98.5 MB", "None."]:
		assert_string_contains(md, part)
	for kind: StringName in NewGame.create_world(1).entities.kinds():
		assert_string_contains(md, "| %s |" % kind)


func test_headless_report_says_fps_is_not_measured() -> void:
	var r: BenchReport = _report()
	r.headless = true
	r.problems = PackedStringArray(["something odd"])
	var md: String = r.to_markdown()
	assert_string_contains(md, "headless (no rendering)")
	assert_string_contains(md, "n/a (headless)")
	assert_string_contains(md, "- something odd")


func test_write_creates_the_folder_and_the_file() -> void:
	var path: String = OUT_DIR.path_join("sub/empty.md")
	var r: BenchReport = _report()
	assert_eq(r.write(path), OK)
	var text: String = FileAccess.get_file_as_string(path)
	assert_eq(text, r.to_markdown())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(OUT_DIR.path_join("sub")))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(OUT_DIR))
