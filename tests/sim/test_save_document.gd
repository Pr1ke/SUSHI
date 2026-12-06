extends GutTest
## SaveDocument and SaveFormat (M0-04): the world document, its JSON form and
## the meta shape. No files.


func before_all() -> void:
	CommandRegistry.shared().register(CounterAddCommand)


func test_document_is_the_world_dict_with_the_schema_first() -> void:
	var world: SimWorld = SaveTestSupport.counter_world(77)
	var doc: SaveDocument = SaveDocument.from_world(world)
	assert_true(doc.is_ok())
	assert_eq(str(doc.data.keys()[0]), "schema")
	assert_eq(doc.schema(), SaveFormat.CURRENT_SCHEMA)
	for key: Variant in world.to_dict():
		assert_true(doc.data.has(key), "has %s" % key)
	assert_eq(doc.world_seed(), 77)


func test_json_round_trip_keeps_the_state_hash_and_the_future() -> void:
	var world: SimWorld = SaveTestSupport.counter_world(1234)
	SaveTestSupport.run_with_commands(world, 900)
	world.commands.push(CounterAddCommand.new(3))   # queued commands are state too
	var doc: SaveDocument = SaveDocument.from_json(SaveDocument.from_world(world).to_json())
	assert_true(doc.is_ok(), doc.error)
	var loaded: SimWorld = doc.to_world(SaveTestSupport.counter_factory())
	assert_not_null(loaded)
	assert_eq(loaded.state_hash(), world.state_hash())
	assert_eq(loaded.commands.size(), 1)
	SaveTestSupport.run_with_commands(world, 1500)
	SaveTestSupport.run_with_commands(loaded, 1500)
	assert_eq(loaded.state_hash(), world.state_hash(), "both keep running identically")


func test_large_seed_and_floats_survive_exactly() -> void:
	var world: SimWorld = SaveTestSupport.counter_world(9007199254740993)   # 2^53 + 1
	var doc: SaveDocument = SaveDocument.from_world(world)
	doc.data["probe"] = {"third": 1.0 / 3.0, "tiny": 1e-300, "pi": PI}
	var back: SaveDocument = SaveDocument.from_json(doc.to_json())
	assert_eq(back.world_seed(), 9007199254740993)
	var probe: Dictionary = DataRead.as_dict(back.data.get("probe"))
	assert_eq(DataRead.as_float(probe.get("third")), 1.0 / 3.0)
	assert_eq(DataRead.as_float(probe.get("tiny")), 1e-300)
	assert_eq(DataRead.as_float(probe.get("pi")), PI)


func test_dictionary_order_is_kept() -> void:
	# Keys are not sorted, so a system iterating a saved Dictionary sees the same
	# order after loading ("10" would sort before "9").
	var doc: SaveDocument = SaveDocument.new({"schema": 1, "map": {"9": 0, "10": 1, "b": 2, "a": 3}})
	var back: SaveDocument = SaveDocument.from_json(doc.to_json())
	assert_eq(DataRead.as_dict(back.data.get("map")).keys(), ["9", "10", "b", "a"])


func test_bad_text_is_reported_not_raised() -> void:
	var cases: Dictionary[String, String] = {
		"{ not json": "not valid JSON",
		"[1, 2]": "not a JSON object",
		"{\"seed\": \"1\"}": "no valid \"schema\"",
		"{\"schema\": 0}": "no valid \"schema\"",
		"{\"schema\": 1.5}": "no valid \"schema\"",
		"{\"schema\": \"1\"}": "no valid \"schema\"",
	}
	for text: String in cases:
		var doc: SaveDocument = SaveDocument.from_json(text)
		assert_false(doc.is_ok(), text)
		assert_string_contains(doc.error, cases[text])
		assert_eq(doc.data, {}, text)


func test_schema_reads_json_floats() -> void:
	assert_eq(SaveDocument.read_schema({"schema": 3.0}), 3)
	assert_eq(SaveDocument.read_schema({"schema": 2}), 2)
	assert_eq(SaveDocument.read_schema({}), 0)


func test_to_world_without_a_factory_uses_the_default_world() -> void:
	var world: SimWorld = SimWorld.create_default(5)
	for i: int in 40:
		world.step()
	var doc: SaveDocument = SaveDocument.from_json(SaveDocument.from_world(world).to_json())
	var loaded: SimWorld = doc.to_world()
	assert_eq(loaded.system_ids(), world.system_ids())
	assert_eq(loaded.state_hash(), world.state_hash())


func test_a_factory_that_returns_no_world_is_an_error() -> void:
	var doc: SaveDocument = SaveDocument.from_world(SimWorld.new(1))
	var loaded: SimWorld = doc.to_world(func(_s: int) -> Variant: return null)
	assert_null(loaded)
	assert_string_contains(doc.error, "factory")


func test_meta_shape() -> void:
	var world: SimWorld = SimWorld.new(1)
	var meta: Dictionary = SaveFormat.build_meta(world, "farm", "manual", 1796515200.5, 42.0, "0.0.1")
	assert_eq(DataRead.as_int(meta.get("schema")), SaveFormat.CURRENT_SCHEMA)
	assert_eq(str(meta.get("slot")), "farm")
	assert_eq(str(meta.get("reason")), "manual")
	assert_eq(DataRead.as_float(meta.get("saved_at_utc")), 1796515200.5)
	assert_eq(DataRead.as_float(meta.get("playtime_sec")), 42.0)
	assert_eq(DataRead.as_int(meta.get("tick")), 0)
	assert_eq(DataRead.as_int(meta.get("day")), 1)
	assert_eq(str(meta.get("time")), "06:00")
	assert_eq(str(meta.get("game_version")), "0.0.1")
	for key: String in ["coins", "stars", "thumbnail"]:
		assert_true(meta.has(key) and meta[key] == null, "%s is present and null" % key)
