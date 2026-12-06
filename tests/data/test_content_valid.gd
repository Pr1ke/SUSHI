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
