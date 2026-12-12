extends GutTest
## M1-06: the [code]staff[/code] section of data/balance.json reads into
## BalanceDef.staff (StaffTuning): every field, the farm shift window, the job
## priority and work-time tables, the hire candidates, and validation errors.

const MIN_DIR: String = "res://tests/fixtures/content_min"

var _base: Dictionary[String, String] = {}


func before_all() -> void:
	_base = ContentLoader.read_dir(MIN_DIR)


## The fixture base with [param files] (file name → JSON text) replaced.
func _with(files: Dictionary) -> ContentDB:
	var texts: Dictionary[String, String] = _base.duplicate()
	for file: Variant in files:
		texts[str(file)] = str(files[file])
	return ContentDB.from_texts(texts)


func test_staff_section_reads_every_field() -> void:
	var s: StaffTuning = ContentDB.shared().balance().staff
	assert_eq(s.walk_tiles_per_min, 1.33)
	assert_eq(s.path_requests_per_tick, 20)
	assert_eq(s.assign_interval_ticks, 5)
	assert_eq(s.scan_interval_ticks, 25)
	assert_eq(s.max_posts_per_scan, 50)
	assert_eq(s.unreachable_retry_minutes, 30.0)
	assert_eq(s.map_transfer_minutes, 2.0)
	assert_eq(s.skill_speed_step, 0.1)
	assert_eq(s.feed_refill_below, 0.5)
	assert_eq(s.ff_jobs_per_step, 6)
	assert_eq(s.auto_harvest_share, 0.5)
	assert_eq(s.farm_shift.start_minute, 360)
	assert_eq(s.farm_shift.end_minute, 1080)
	assert_eq(s.restaurant_shift_margin_minutes, 60)
	assert_eq(s.job_priority[&"clicked"], 100)
	assert_eq(s.job_priority[&"haul"], 30)
	assert_eq(s.job_priority[&"operate"], 45, "the operate job's priority (design M1-08 §3)")
	assert_eq(s.work_minutes[&"harvest_tank"], 10.0)
	assert_eq(s.work_minutes[&"feed"], 2.0)
	assert_eq(s.hire_candidates.size(), 6)
	assert_eq(s.hire_candidates[3].display_name, "Aiko")
	assert_eq(s.hire_candidates[3].role, &"cook")
	assert_eq(s.hire_candidates[3].skill, 2)
	assert_eq(s.hire_candidates[3].map, &"shack")


func test_a_bad_staff_value_is_reported() -> void:
	var sections: Array = JSON.parse_string(_base["balance.json"])
	for section: Dictionary in sections:
		if str(section.get("id")) == "staff":
			section["walk_tiles_per_min"] = 0
	var db: ContentDB = _with({"balance.json": JSON.stringify(sections)})
	var lines: PackedStringArray = db.error_lines()
	var matching: int = 0
	for line: String in lines:
		if line.begins_with("balance.json [staff] walk_tiles_per_min"):
			matching += 1
	assert_eq(matching, 1)
	assert_false(db.is_valid())


func test_a_candidate_needs_a_wage_role() -> void:
	var sections: Array = JSON.parse_string(_base["balance.json"])
	for section: Dictionary in sections:
		if str(section.get("id")) == "staff":
			var candidates: Array = section["hire_candidates"]
			var first: Dictionary = candidates[0]
			first["role"] = "astronaut"
	var db: ContentDB = _with({"balance.json": JSON.stringify(sections)})
	var lines: PackedStringArray = db.error_lines()
	var matching: int = 0
	for line: String in lines:
		if line.contains("hire_candidates[0].role"):
			matching += 1
	assert_eq(matching, 1)
