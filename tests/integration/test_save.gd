extends GutTest
## Save files (M0-04, TECH §8 and §10): round trips keep the state hash, old
## schemas migrate, and a save killed at any point leaves the previous save
## intact. Every test writes under its own user://test_saves/... folder.

## Fixture saves, one folder per old schema.
const FIXTURES: String = "res://tests/fixtures/saves"
## state_hash of the world the schema 1 fixture was made from (counter world,
## seed 20261206, 1,200 ticks with commands, one command still queued).
const FIXTURE_HASH: int = -8905388533837115499

var _root: String
var _store: SaveStore


func before_all() -> void:
	CommandRegistry.shared().register(CounterAddCommand)


func before_each() -> void:
	_root = SaveTestSupport.unique_root("save")
	_store = SaveStore.new(_root)


func after_each() -> void:
	SaveTestSupport.remove_root(_root)


func _meta(world: SimWorld, slot: String, saved_at: float = 1000.0) -> Dictionary:
	return SaveFormat.build_meta(world, slot, "manual", saved_at, 0.0, "test")


func _save(world: SimWorld, slot: String, saved_at: float = 1000.0) -> Error:
	return _store.write(slot, SaveDocument.from_world(world), _meta(world, slot, saved_at))


func _load(slot: String, store: SaveStore = _store) -> SimWorld:
	return store.load_world(slot, SaveTestSupport.counter_factory())


## Copies fixture slot [param fixture] into the test folder (reads may tidy a slot,
## so the repository copy is never opened by the store).
func _copy_fixture(fixture: String) -> void:
	var from: String = FIXTURES.path_join(fixture)
	var to: String = _root.path_join(fixture)
	DirAccess.make_dir_recursive_absolute(to)
	for file: String in DirAccess.get_files_at(from):
		assert_eq(DirAccess.copy_absolute(from.path_join(file), to.path_join(file)), OK)


# --- Round trips ----------------------------------------------------------------

func test_round_trip_right_after_creation() -> void:
	var world: SimWorld = SaveTestSupport.counter_world(424242)
	assert_eq(_save(world, "fresh"), OK, _store.last_error)
	var loaded: SimWorld = _load("fresh")
	assert_not_null(loaded, _store.last_error)
	assert_eq(loaded.state_hash(), world.state_hash())
	assert_eq(loaded.tick, 0)


func test_round_trip_of_a_default_world() -> void:
	var world: SimWorld = SimWorld.create_default(31)
	assert_eq(_save(world, "default"), OK, _store.last_error)
	var loaded: SimWorld = _store.load_world("default")
	assert_eq(loaded.state_hash(), world.state_hash())


func test_round_trip_after_5000_ticks_with_commands() -> void:
	var world: SimWorld = SaveTestSupport.counter_world(20261205)
	SaveTestSupport.run_with_commands(world, 5000)
	world.commands.push(CounterAddCommand.new(1))   # queued between frames: saved too
	var counter: CounterSystem = world.system(CounterSystem.ID) as CounterSystem
	assert_gt(counter.history.size(), 10, "commands really applied")
	assert_eq(_save(world, "midgame"), OK, _store.last_error)
	var loaded: SimWorld = _load("midgame")
	assert_not_null(loaded, _store.last_error)
	gut.p("state_hash at tick 5000: %d" % world.state_hash())
	assert_eq(loaded.tick, 5000)
	assert_eq(loaded.state_hash(), world.state_hash())
	# And the future is the same: both run 2,000 more ticks with the same commands.
	SaveTestSupport.run_with_commands(world, 7000)
	SaveTestSupport.run_with_commands(loaded, 7000)
	assert_eq(loaded.state_hash(), world.state_hash())


func test_saving_again_replaces_the_slot() -> void:
	var world: SimWorld = SaveTestSupport.counter_world(8)
	assert_eq(_save(world, "slot"), OK)
	SaveTestSupport.run_with_commands(world, 300)
	assert_eq(_save(world, "slot"), OK)
	assert_eq(_load("slot").state_hash(), world.state_hash())
	assert_eq(DirAccess.get_directories_at(_root), PackedStringArray(["slot"]), "no .tmp or .old left")


# --- Schema migration -------------------------------------------------------------

func test_schema_1_fixture_loads_through_the_dummy_migration_to_schema_2() -> void:
	_copy_fixture("schema_1")
	var migrator: SaveMigrator = SaveMigrator.new([DummySaveMigration.new()], 2)
	var store: SaveStore = SaveStore.new(_root, migrator)
	var doc: SaveDocument = store.read_document("schema_1")
	assert_true(doc.is_ok(), doc.error)
	assert_eq(doc.schema(), 2, "migrated to schema 2")
	var loaded: SimWorld = doc.to_world(SaveTestSupport.counter_factory())
	var counter: CounterSystem = loaded.system(CounterSystem.ID) as CounterSystem
	assert_eq(counter.value, 80, "'count' became 'value'")
	assert_eq(loaded.tick, 1200)
	assert_eq(loaded.commands.size(), 1, "the queued command came back")
	assert_eq(loaded.state_hash(), FIXTURE_HASH, "same state as the world the fixture was saved from")


func test_without_the_migration_the_old_field_is_lost() -> void:
	# The game's migrator (schema 1 = current) doesn't rewrite the fixture, so
	# the counter value stays 0: the dummy step above is what restored it.
	_copy_fixture("schema_1")
	var loaded: SimWorld = _load("schema_1")
	var counter: CounterSystem = loaded.system(CounterSystem.ID) as CounterSystem
	assert_eq(counter.value, 0)
	assert_ne(loaded.state_hash(), FIXTURE_HASH)


func test_every_fixture_schema_loads_with_the_game_migrator() -> void:
	var names: PackedStringArray = DirAccess.get_directories_at(FIXTURES)
	assert_gt(names.size(), 0)
	for fixture: String in names:
		assert_true(fixture.begins_with("schema_"), fixture)
		_copy_fixture(fixture)
		var doc: SaveDocument = _store.read_document(fixture)
		assert_true(doc.is_ok(), "%s: %s" % [fixture, doc.error])
		assert_eq(doc.schema(), SaveFormat.CURRENT_SCHEMA, fixture)


func test_a_save_from_a_newer_version_is_refused() -> void:
	var world: SimWorld = SaveTestSupport.counter_world(3)
	var doc: SaveDocument = SaveDocument.from_world(world)
	doc.data["schema"] = SaveFormat.CURRENT_SCHEMA + 1
	assert_eq(_store.write("future", doc, _meta(world, "future")), OK)
	assert_null(_load("future"))
	assert_string_contains(_store.last_error, "newer version")


# --- Interrupted saves ------------------------------------------------------------

func test_a_save_killed_at_any_point_leaves_a_whole_save() -> void:
	for point: StringName in SaveStore.CRASH_POINTS:
		var slot: String = "crash_%s" % point
		var world: SimWorld = SaveTestSupport.counter_world(99)
		SaveTestSupport.run_with_commands(world, 400)
		assert_eq(_save(world, slot, 1000.0), OK)
		var before: int = world.state_hash()
		SaveTestSupport.run_with_commands(world, 900)
		var after: int = world.state_hash()

		_store.crash_at = point
		assert_eq(_save(world, slot, 2000.0), FAILED, "%s: the save was cut short" % point)
		assert_string_contains(_store.last_error, "simulated crash")
		_store.crash_at = &""

		# A new process: a fresh store over the same folder.
		var restarted: SaveStore = SaveStore.new(_root)
		var loaded: SimWorld = _load(slot, restarted)
		assert_not_null(loaded, "%s: %s" % [point, restarted.last_error])
		# Until the new folder is renamed into place the old save stands;
		# after that rename (the commit point) the new one does.
		var expected: int = after if point == &"swapped" else before
		assert_eq(loaded.state_hash(), expected, "%s: a whole save, never a mix" % point)
		assert_eq(DataRead.as_float(restarted.read_meta(slot).get("saved_at_utc")),
				2000.0 if point == &"swapped" else 1000.0, "%s: meta matches the world" % point)
		assert_false(DirAccess.dir_exists_absolute(restarted.slot_dir(slot) + ".tmp"), "%s: .tmp tidied" % point)
		assert_false(DirAccess.dir_exists_absolute(restarted.slot_dir(slot) + ".old"), "%s: .old tidied" % point)

		# And saving works again afterwards.
		assert_eq(restarted.write(slot, SaveDocument.from_world(world), _meta(world, slot, 3000.0)), OK)
		assert_eq(_load(slot, restarted).state_hash(), after, point)


func test_a_half_written_leftover_is_ignored() -> void:
	var world: SimWorld = SaveTestSupport.counter_world(12)
	assert_eq(_save(world, "farm"), OK)
	# A previous run died while writing: garbage in farm.tmp.
	var stage: String = _store.slot_dir("farm") + ".tmp"
	DirAccess.make_dir_recursive_absolute(stage)
	var junk: FileAccess = FileAccess.open(stage.path_join(SaveFormat.WORLD_FILE), FileAccess.WRITE)
	junk.store_string("\u001f\u008b half a file")
	junk.close()
	assert_eq(_load("farm").state_hash(), world.state_hash())
	assert_false(DirAccess.dir_exists_absolute(stage))


func test_a_failed_save_keeps_the_previous_one() -> void:
	var world: SimWorld = SaveTestSupport.counter_world(12)
	assert_eq(_save(world, "farm"), OK)
	var broken: SaveDocument = SaveDocument.from_json("{")
	assert_eq(_store.write("farm", broken, {}), ERR_INVALID_DATA)
	assert_eq(_load("farm").state_hash(), world.state_hash())


# --- Damaged and missing files ----------------------------------------------------

func _replace_world_file(slot: String, bytes: PackedByteArray) -> void:
	var file: FileAccess = FileAccess.open(_store.slot_dir(slot).path_join(SaveFormat.WORLD_FILE), FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


func test_a_world_file_that_is_not_compressed_is_reported() -> void:
	assert_eq(_save(SaveTestSupport.counter_world(1), "farm"), OK)
	_replace_world_file("farm", "{\"schema\": 1}".to_utf8_buffer())
	assert_null(_load("farm"))
	assert_string_contains(_store.last_error, "not a compressed save")


func test_gzip_that_is_not_json_is_reported() -> void:
	assert_eq(_save(SaveTestSupport.counter_world(1), "farm"), OK)
	_replace_world_file("farm", "not json".to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))
	assert_null(_load("farm"))
	assert_string_contains(_store.last_error, "not valid JSON")


func test_a_truncated_world_file_is_reported() -> void:
	var world: SimWorld = SaveTestSupport.counter_world(1)
	SaveTestSupport.run_with_commands(world, 2000)
	assert_eq(_save(world, "farm"), OK)
	var path: String = _store.slot_dir("farm").path_join(SaveFormat.WORLD_FILE)
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	_replace_world_file("farm", bytes.slice(0, bytes.size() >> 1))
	assert_null(_load("farm"))
	assert_string_contains(_store.last_error, "is damaged")
	assert_engine_error("Decompression failed")   # the engine also logs the cut stream


func test_a_godot_compressed_world_file_is_read_too() -> void:
	var world: SimWorld = SaveTestSupport.counter_world(6)
	assert_eq(_save(world, "farm"), OK)
	var path: String = _store.slot_dir("farm").path_join(SaveFormat.WORLD_FILE)
	var file: FileAccess = FileAccess.open_compressed(path, FileAccess.WRITE, FileAccess.COMPRESSION_GZIP)
	file.store_string(SaveDocument.from_world(world).to_json())
	file.close()
	assert_eq(FileAccess.get_file_as_bytes(path).slice(0, 4).get_string_from_ascii(), "GCPF")
	assert_eq(_load("farm").state_hash(), world.state_hash())


func test_missing_and_invalid_slots() -> void:
	assert_null(_load("nothing_here"))
	assert_string_contains(_store.last_error, "no save called")
	for bad: String in ["", "Farm", "my farm", "a.b", "../escape", "x".repeat(41)]:
		assert_false(SaveStore.is_valid_slot_name(bad), bad)
		assert_eq(_save(SaveTestSupport.counter_world(1), bad), ERR_INVALID_PARAMETER, bad)
	for good: String in ["farm", "slot_2", "my-farm", "autosave_1"]:
		assert_true(SaveStore.is_valid_slot_name(good), good)


# --- Slots ------------------------------------------------------------------------

func test_slots_are_listed_newest_first_with_their_meta() -> void:
	var world: SimWorld = SaveTestSupport.counter_world(1)
	assert_eq(_save(world, "old", 100.0), OK)
	assert_eq(_save(world, "new", 300.0), OK)
	assert_eq(_save(world, "mid", 200.0), OK)
	var slots: Array[String] = []
	for entry: Dictionary in _store.list_slots():
		slots.append(str(entry["slot"]))
		assert_eq(str(entry.get("thumbnail_path")), "")
		assert_eq(str(entry.get("reason")), "manual")
	assert_eq(slots, ["new", "mid", "old"] as Array[String])
	assert_eq(_store.latest_slot(), "new")
	assert_eq(_store.delete_slot("new"), OK)
	assert_false(_store.has_slot("new"))
	assert_eq(_store.latest_slot(), "mid")


func test_no_saves_at_all() -> void:
	assert_eq(_store.list_slots(), [] as Array[Dictionary])
	assert_eq(_store.latest_slot(), "")
	assert_eq(_store.next_autosave_slot(), "autosave_1")


func test_autosave_slots_rotate_oldest_first() -> void:
	var world: SimWorld = SaveTestSupport.counter_world(1)
	var order: Array[String] = []
	for i: int in 5:
		var slot: String = _store.next_autosave_slot()
		order.append(slot)
		assert_eq(_save(world, slot, 100.0 + i), OK)
	assert_eq(order, ["autosave_1", "autosave_2", "autosave_3", "autosave_1", "autosave_2"] as Array[String])
	assert_eq(_store.latest_slot(), "autosave_2")


func test_a_thumbnail_is_written_when_given() -> void:
	var world: SimWorld = SaveTestSupport.counter_world(1)
	var image: Image = Image.create(32, 18, false, Image.FORMAT_RGB8)
	image.fill(Color(0.2, 0.6, 0.8))
	assert_eq(_store.write("pic", SaveDocument.from_world(world), _meta(world, "pic"), image), OK)
	var meta: Dictionary = _store.read_meta("pic")
	assert_eq(str(meta.get("thumbnail")), SaveFormat.THUMB_FILE)
	var entry: Dictionary = _store.list_slots()[0]
	var loaded: Image = Image.load_from_file(str(entry["thumbnail_path"]))
	assert_eq(loaded.get_size(), Vector2i(32, 18))
