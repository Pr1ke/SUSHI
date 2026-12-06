extends GutTest
## SaveMigrator (M0-04): steps chain one after another, newer saves are
## refused, gaps and step failures are reported. No files.


## Appends its from-schema to data["trail"]; fails when told to.
class TrailStep:
	extends SaveMigration

	var _from: int
	var _fail: String

	func _init(from: int = 1, fail: String = "") -> void:
		_from = from
		_fail = fail

	func from_schema() -> int:
		return _from

	func migrate(data: Dictionary) -> String:
		if not _fail.is_empty():
			return _fail
		var trail: Array = DataRead.as_array(data.get("trail"))
		trail.append(_from)
		data["trail"] = trail
		return ""


func _doc(schema: int) -> SaveDocument:
	return SaveDocument.new({"schema": schema, "trail": []})


func test_steps_run_in_order_up_to_the_target() -> void:
	var migrator: SaveMigrator = SaveMigrator.new([TrailStep.new(3), TrailStep.new(1), TrailStep.new(2)], 4)
	assert_true(migrator.is_complete(), "\n".join(migrator.problems))
	var doc: SaveDocument = _doc(1)
	assert_true(migrator.migrate(doc), doc.error)
	assert_eq(doc.schema(), 4)
	assert_eq(DataRead.as_array(doc.data.get("trail")), [1, 2, 3])
	var later: SaveDocument = _doc(3)
	assert_true(migrator.migrate(later))
	assert_eq(DataRead.as_array(later.data.get("trail")), [3], "only the steps it needs")


func test_a_current_document_is_left_alone() -> void:
	var migrator: SaveMigrator = SaveMigrator.new([TrailStep.new(1)], 2)
	var doc: SaveDocument = _doc(2)
	assert_true(migrator.migrate(doc))
	assert_eq(DataRead.as_array(doc.data.get("trail")), [])


func test_a_newer_save_is_refused() -> void:
	var doc: SaveDocument = _doc(SaveFormat.CURRENT_SCHEMA + 1)
	assert_false(SaveMigrator.new().migrate(doc))
	assert_string_contains(doc.error, "newer version")


func test_a_missing_step_is_reported() -> void:
	var migrator: SaveMigrator = SaveMigrator.new([TrailStep.new(1)], 3)
	assert_false(migrator.is_complete())
	assert_eq(migrator.problems, ["no migration from schema 2 to 3"] as Array[String])
	var doc: SaveDocument = _doc(1)
	assert_false(migrator.migrate(doc))
	assert_string_contains(doc.error, "no migration from schema 2 to 3")


func test_duplicate_and_out_of_range_steps_are_problems() -> void:
	var migrator: SaveMigrator = SaveMigrator.new([TrailStep.new(1), TrailStep.new(1), TrailStep.new(5)], 2)
	assert_eq(migrator.problems.size(), 2, "\n".join(migrator.problems))
	assert_eq(migrator.step_count(), 1)


func test_a_failing_step_stops_the_migration() -> void:
	var migrator: SaveMigrator = SaveMigrator.new([TrailStep.new(1), TrailStep.new(2, "bad crops")], 3)
	var doc: SaveDocument = _doc(1)
	assert_false(migrator.migrate(doc))
	assert_eq(doc.error, "can't upgrade the save from schema 2: bad crops")


func test_a_broken_document_is_not_migrated() -> void:
	var doc: SaveDocument = SaveDocument.from_json("nope")
	assert_false(SaveMigrator.new().migrate(doc))
	assert_string_contains(doc.error, "not valid JSON")


func test_the_game_migrator_is_complete() -> void:
	var migrator: SaveMigrator = SaveMigrator.create_default()
	assert_eq(migrator.target_schema, SaveFormat.CURRENT_SCHEMA)
	assert_eq(migrator.step_count(), SaveFormat.CURRENT_SCHEMA - 1)
	assert_true(migrator.is_complete(), "\n".join(migrator.problems))


func test_steps_are_discovered_by_folder() -> void:
	# The game looks in src/core/save/migrations/; the same discovery finds the
	# test-only step under tests/support/save_migrations/.
	var migrator: SaveMigrator = SaveMigrator.create_default("res://tests/support/save_migrations/", 2)
	assert_eq(migrator.step_count(), 1)
	assert_true(migrator.is_complete(), "\n".join(migrator.problems))
	assert_false(SaveMigrator.create_default().step_count() > SaveFormat.CURRENT_SCHEMA - 1,
			"test steps never leak into the game's migrator")
