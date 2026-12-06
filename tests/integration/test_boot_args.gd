extends GutTest
## M0-08: BootArgs parses the scenario, camera, time, shot, quit and balance
## arguments, and each bad value gives one clear line.


func _parse(args: Array[String]) -> BootArgs:
	return BootArgs.parse(PackedStringArray(args))


func test_no_arguments_means_a_normal_start() -> void:
	var b: BootArgs = _parse([])
	assert_eq(b.errors, PackedStringArray())
	assert_eq(b.scenario, "")
	assert_false(b.has_time())
	assert_false(b.is_scripted())
	assert_eq(b.headless_days, 0)


func test_a_screenshot_run() -> void:
	var b: BootArgs = _parse(["--scenario=style_frame", "--camera=tank", "--time=17:30",
			"--shot=out/screens/a.png", "--quit", "--cam-size=12", "--sim-speed=4"])
	assert_eq(b.errors, PackedStringArray(), "other nodes' arguments are ignored")
	assert_eq(b.scenario, "style_frame")
	assert_eq(b.camera, "tank")
	assert_eq(b.time, Vector2i(17, 30))
	assert_eq(b.shot, "out/screens/a.png")
	assert_true(b.quit)
	assert_true(b.is_scripted())


func test_a_balance_run() -> void:
	var b: BootArgs = _parse(["--scenario=empty", "--headless-run=3", "--balance-out=C:/x/out", "--balance-stamp=s1"])
	assert_eq(b.errors, PackedStringArray())
	assert_eq(b.headless_days, 3)
	assert_eq(b.balance_out, "C:/x/out")
	assert_eq(b.balance_stamp, "s1")
	assert_true(b.is_scripted())
	assert_eq(_parse(["--headless-run=1"]).balance_out, BootArgs.DEFAULT_BALANCE_OUT)
	assert_true(_parse(["--headless-run=two"]).is_scripted(), "a bad value still exits (code 1) instead of running on")


func test_bad_values_give_one_line_each() -> void:
	var cases: Array[Array] = [
		[["--time=25:00"], "--time"],
		[["--time=noon"], "--time"],
		[["--headless-run=0"], "--headless-run"],
		[["--headless-run=two"], "--headless-run"],
		[["--scenario="], "--scenario"],
		[["--camera=tank"], "--scenario=<name>"],
	]
	for case: Array in cases:
		var args: Array[String] = []
		var raw: Array = case[0]
		args.assign(raw)
		var b: BootArgs = _parse(args)
		assert_eq(b.errors.size(), 1, "%s:\n%s" % [args, "\n".join(b.errors)])
		if b.errors.size() == 1:
			assert_string_contains(b.errors[0], str(case[1]))


func test_resolve_path() -> void:
	var root: String = ProjectSettings.globalize_path("res://")
	assert_eq(BootArgs.resolve_path("out/balance"), root.path_join("out/balance"))
	assert_eq(BootArgs.resolve_path("C:/tmp/b"), "C:/tmp/b")


func test_the_boot_autoload_is_registered_last_and_idle_in_tests() -> void:
	assert_eq(str(ProjectSettings.get_setting("autoload/Boot")), "*res://src/app/boot.gd")
	var boot: Node = get_tree().root.get_node_or_null("Boot")
	assert_not_null(boot, "Boot autoload exists")
	if boot == null:
		return
	var loaded: Object = boot.get(&"scenario")
	var preset: Object = boot.get(&"camera")
	assert_null(loaded, "no scenario in a test run")
	assert_null(preset)


func test_warmup_ticks() -> void:
	assert_eq(_parse([]).warmup_ticks, 0)
	var b: BootArgs = _parse(["--scenario=style_frame", "--warmup-ticks=200"])
	assert_eq(b.errors, PackedStringArray())
	assert_eq(b.warmup_ticks, 200)
	for bad: String in ["--warmup-ticks=-1", "--warmup-ticks=lots"]:
		var e: BootArgs = _parse([bad])
		assert_eq(e.errors.size(), 1, bad)
		if e.errors.size() == 1:
			assert_string_contains(e.errors[0], "--warmup-ticks")
