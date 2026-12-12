extends GutTest
## M0-08: the balance harness runs a scenario headless, samples every metric
## source once per game hour, and writes a CSV and a markdown summary.


## A test-only source: the number of structures on the farm.
class StructureCount:
	extends MetricSource

	func source_id() -> StringName:
		return &"test_structures"

	func columns() -> PackedStringArray:
		return PackedStringArray(["structures"])

	func sample(world: SimWorld) -> Array:
		var farm: WorldGrid = world.map(&"farm")
		return [farm.structure_count() if farm != null else 0]


func test_one_day_of_the_empty_scenario_gives_24_rows() -> void:
	var run: BalanceRun = BalanceRun.execute(ScenarioLoader.load_named("empty"), 1)
	assert_true(run.is_ok(), "\n".join(run.errors))
	assert_eq(run.rows.size(), 24, "one row per game hour")
	assert_eq(run.ticks_run, GameClock.TICKS_PER_DAY)
	var cols: PackedStringArray = run.columns()
	assert_eq(cols[0], BalanceRun.HOUR_COLUMN)
	for col: String in ["tick", "day", "hour", "coins"]:
		assert_true(cols.has(col), "core metric %s" % col)
	var csv: PackedStringArray = run.to_csv().strip_edges().split("\n")
	assert_eq(csv.size(), 25, "header + 24 rows")
	assert_eq(csv[0], ",".join(cols))
	# Only the core columns (run_hour + 4) are pinned: domain sources add their own after them.
	# -5 more coins per hour: the export dock's running cost (M1-17)
	assert_eq(_core(csv[1]), "1,500,1,7,19987", "hour 1: tick 500, day 1 07:00; the starting well pump, the shack fridge and the dock run for 13 c an hour")
	assert_eq(_core(csv[24]), "24,12000,2,6,19688", "24 hours of running costs (13 c/h: +5 c/h the export dock, M1-17)")
	var md: String = run.to_markdown("empty_x.csv")
	assert_string_contains(md, "# Balance run: empty")
	assert_string_contains(md, "| coins | 20000 | 19688 | 19688 | 20000 | -312 |", "-312 = 24 h x 13 c/h (the dock adds 5 c/h, M1-17)")
	assert_string_contains(md, "empty_x.csv")
	assert_string_contains(md, "## Checks against CONTENT §12")


func test_the_same_run_gives_the_same_numbers() -> void:
	var a: BalanceRun = BalanceRun.execute(ScenarioLoader.load_named("style_frame"), 1)
	var b: BalanceRun = BalanceRun.execute(ScenarioLoader.load_named("style_frame"), 1)
	assert_eq(a.to_csv(), b.to_csv())
	assert_eq(a.final_hash, b.final_hash)


func test_metric_sources_register_in_order() -> void:
	var reg: MetricsRegistry = MetricsRegistry.new()
	assert_true(reg.register(StructureCount.new()))
	assert_true(reg.register(CoreMetrics.new()))
	assert_eq(reg.columns(), PackedStringArray(["tick", "day", "hour", "coins", "structures"]), "core first (order 0)")
	var run: BalanceRun = BalanceRun.execute(ScenarioLoader.load_named("style_frame"), 1, reg)
	var first: Array = run.rows[0]
	assert_eq(first.size(), 6)
	var structures: int = first[5]
	assert_eq(structures, 19, "12 starting structures (M1-17 added the export dock) + 7 placed by the scenario")


func test_duplicate_sources_and_columns_are_refused() -> void:
	var reg: MetricsRegistry = MetricsRegistry.new()
	assert_true(reg.register(CoreMetrics.new()))
	assert_false(reg.register(CoreMetrics.new()))
	assert_push_error("already registered")
	assert_eq(reg.columns().size(), 4)


func test_the_shared_registry_finds_the_core_metrics() -> void:
	var cols: PackedStringArray = MetricsRegistry.shared().columns()
	assert_eq(cols.slice(0, 4), PackedStringArray(["tick", "day", "hour", "coins"]))


func test_a_broken_scenario_is_not_run() -> void:
	var run: BalanceRun = BalanceRun.execute(ScenarioLoader.parse("{}", "bad.json"), 1)
	assert_false(run.is_ok())
	assert_eq(run.rows.size(), 0)
	assert_eq(run.errors.size(), 1)
	assert_string_contains(run.to_markdown(), "seed: missing")


func test_write_files() -> void:
	var dir: String = "user://test_balance_%d" % Time.get_ticks_usec()
	var run: BalanceRun = BalanceRun.execute(ScenarioLoader.load_named("empty"), 1)
	assert_eq(run.write_files(dir, "stamp"), OK)
	assert_true(run.csv_path.ends_with("empty_stamp.csv"), run.csv_path)
	assert_true(FileAccess.file_exists(run.csv_path))
	assert_true(FileAccess.file_exists(run.md_path))
	assert_eq(FileAccess.get_file_as_string(run.csv_path), run.to_csv())
	DirAccess.remove_absolute(run.csv_path)
	DirAccess.remove_absolute(run.md_path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir))


func test_format_value() -> void:
	assert_eq(BalanceRun.format_value(3), "3")
	assert_eq(BalanceRun.format_value(2.5), "2.5")
	assert_eq(BalanceRun.format_value(1.0 / 3.0), "0.3333")
	assert_eq(BalanceRun.format_value(true), "1")
	assert_eq(BalanceRun.format_value("a,\"b\""), "\"a,\"\"b\"\"\"")


## The run_hour and core metric fields of a CSV row (the first five).
func _core(row: String) -> String:
	return ",".join(row.split(",").slice(0, 5))
