extends GutTest
## The real data in data/ validates, and each broken fixture fails with exactly
## the expected, clear message (TECH §9, M0-03 acceptance).
##
## Fixtures: tests/fixtures/content_min/ is a small valid content set owned by
## the tests (so the data can grow without breaking them). Each folder under
## tests/fixtures/content_broken/ holds one or two files that replace the
## same-named files of content_min and break it in one way.

const MIN_DIR: String = "res://tests/fixtures/content_min"
const BROKEN_DIR: String = "res://tests/fixtures/content_broken"


func _broken(case_name: String) -> PackedStringArray:
	return ContentDB.load_all(MIN_DIR, BROKEN_DIR.path_join(case_name)).error_lines()


func test_real_data_is_valid() -> void:
	var db: ContentDB = ContentDB.load_all()
	assert_eq(db.error_lines(), PackedStringArray(), "data/ has no content errors:\n" + "\n".join(db.error_lines()))
	assert_true(db.is_valid())
	assert_eq(db.fingerprint.length(), 12, "fingerprint is 12 hex digits")


func test_min_fixture_is_valid() -> void:
	var db: ContentDB = ContentDB.load_all(MIN_DIR)
	assert_eq(db.error_lines(), PackedStringArray(), "the fixture base is valid")


func test_broken_missing_field() -> void:
	assert_eq(_broken("missing_field"), PackedStringArray([
		"species.json [salmon] grow_days: missing required field",
	]))


func test_broken_wrong_type() -> void:
	assert_eq(_broken("wrong_type"), PackedStringArray([
		"crops.json [rice] yield_per_tile: expected a whole number, got \"6\"",
	]))


func test_broken_out_of_range() -> void:
	assert_eq(_broken("out_of_range"), PackedStringArray([
		"dishes.json [salmon_nigiri] base_price: must be >= 0, got -240",
	]))


func test_broken_unknown_reference() -> void:
	assert_eq(_broken("unknown_reference"), PackedStringArray([
		"dishes.json [salmon_nigiri] ingredients[0].item: unknown item \"tuna_portion\"",
	]))


func test_broken_duplicate_id() -> void:
	assert_eq(_broken("duplicate_id"), PackedStringArray([
		"items.json [rice]: duplicate id (first defined at entry #5)",
	]))


func test_broken_unreachable_item() -> void:
	assert_eq(_broken("unreachable_item"), PackedStringArray([
		"items.json [wasabi]: unreachable: no species, crop, recipe or supplier offer provides it",
	]))


func test_broken_malformed_json() -> void:
	assert_eq(_broken("malformed_json"), PackedStringArray([
		"research.json: invalid JSON at line 3: Expected ','",
	]))


func test_every_broken_fixture_is_tested() -> void:
	var cases: PackedStringArray = DirAccess.get_directories_at(BROKEN_DIR)
	cases.sort()
	assert_eq(cases, PackedStringArray(["duplicate_id", "malformed_json", "missing_field", "out_of_range",
			"unknown_reference", "unreachable_item", "wrong_type"]), "one test per fixture folder")
	for case_name: String in cases:
		assert_false(_broken(case_name).is_empty(), "%s fails validation" % case_name)
