extends GutTest
## ContentDB loading rules beyond the fixture cases: every error is collected,
## field paths, comments and unknown fields, file-level problems, recipe groups,
## reachability through recipe chains, accessors, and how worlds hold content.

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


func test_collects_every_error_instead_of_stopping() -> void:
	var db: ContentDB = _with({"species.json": JSON.stringify([{
		"id": "salmon", "name": "", "water": "lava", "temp_min": 14, "temp_max": 8, "grow_days": 0,
		"tank_capacity": 2.5, "fry_weight_kg": 0.1, "market_weight_kg": 4, "harvest_item": "salmon", "fry_cost": 60, "min_oxygen": 7,
		"max_nutrients": 60, "unlock": "z9", "grow_dayz": 3, "_comment": "ignored",
	}])})
	assert_eq(db.error_lines(), PackedStringArray([
		"species.json [salmon] name: must not be empty",
		"species.json [salmon] water: must be one of fresh, brackish, salt, got \"lava\"",
		"species.json [salmon] temp_max: must be >= temp_min (14)",
		"species.json [salmon] grow_days: must be > 0, got 0",
		"species.json [salmon] tank_capacity: expected a whole number, got 2.5",
		"species.json [salmon] grow_dayz: unknown field",
		"species.json [salmon] unlock: unknown research node \"z9\"",
	]))


func test_nested_paths_and_bad_ids() -> void:
	var db: ContentDB = _with({"recipes.json": JSON.stringify([
		{"id": "Cook", "name": "x", "group": "rice_cooker", "inputs": [{"item": "rice"}], "outputs": [{"item": "shari"}]},
		{"id": "mill_rice", "name": "Mill", "group": "rice_mill",
			"inputs": [{"item": "paddy_rice", "qty": 0}, 5],
			"outputs": [{"item": "rice", "qty": 8, "chance": 1.5, "extra": true}, {"item": "rice_bran", "qty": 2}]},
		{"id": "fillet_salmon", "name": "Fillet", "group": "fillet", "inputs": [], "outputs": [{"item": "salmon_portion"}]},
	])})
	assert_eq(db.error_lines(), PackedStringArray([
		"recipes.json [entry #1] id: must be lower_snake_case (a-z, 0-9, _), got \"Cook\"",
		"recipes.json [mill_rice] inputs[1]: expected an object, got 5",
		"recipes.json [mill_rice] inputs[0].qty: must be >= 1, got 0",
		"recipes.json [mill_rice] outputs[0].chance: must be <= 1, got 1.5",
		"recipes.json [mill_rice] outputs[0].extra: unknown field",
		"recipes.json [fillet_salmon] inputs: must not be empty",
		"items.json [fish_scraps]: unreachable: no species, crop, recipe or supplier offer provides it",
		"items.json [shari]: unreachable: no species, crop, recipe or supplier offer provides it",
	]))


func test_file_level_problems() -> void:
	var texts: Dictionary[String, String] = _base.duplicate()
	texts.erase("decor.json")
	texts["styles.json"] = "{\"id\": \"modern\"}"
	texts["research.json"] = "[3]"
	var db: ContentDB = ContentDB.from_texts(texts)
	assert_eq(db.error_lines(), PackedStringArray([
		"styles.json: expected an array of objects, got an object",
		"decor.json: file is missing",
		"research.json [entry #1]: expected an object, got 3",
		"customers.json [office] style_affinity.modern: unknown style \"modern\"",
	]))


func test_balance_sections() -> void:
	var sections: Array = JSON.parse_string(_base["balance.json"])
	sections.remove_at(0)                                   # drop "economy"
	sections.append({"id": "weather", "rain": 1})
	var db: ContentDB = _with({"balance.json": JSON.stringify(sections)})
	assert_eq(db.error_lines(), PackedStringArray([
		"balance.json [weather]: unknown section (expected one of economy, restaurant, customers, freshness, quality, crops, livestock, storage, wages, staff, kitchen)",
		"balance.json: missing section \"economy\"",
	]))


func test_recipe_groups_and_dish_stations_need_a_machine() -> void:
	var dishes: Array = JSON.parse_string(_base["dishes.json"])
	var dish: Dictionary = dishes[0]
	dish["station"] = "torch"
	var db: ContentDB = _with({
		"machines.json": "[]",
		"dishes.json": JSON.stringify(dishes),
	})
	assert_eq(db.error_lines(), PackedStringArray([
		"recipes.json [cook_shari] group: no machine has recipe_group \"rice_cooker\"",
		"recipes.json [fillet_salmon] group: no machine has recipe_group \"fillet\"",
		"recipes.json [mill_rice] group: no machine has recipe_group \"rice_mill\"",
		"dishes.json [salmon_nigiri] station: no machine has recipe_group \"torch\"",
	]))


func test_reachability_follows_recipe_chains() -> void:
	# Without the crop, paddy rice has no source, so the whole rice chain is cut off.
	var db: ContentDB = _with({"crops.json": "[]"})
	assert_eq(db.error_lines(), PackedStringArray([
		"items.json [paddy_rice]: unreachable: no species, crop, recipe or supplier offer provides it",
		"items.json [rice]: unreachable: only made by recipes with unreachable inputs (mill_rice)",
		"items.json [rice_bran]: unreachable: only made by recipes with unreachable inputs (mill_rice)",
		"items.json [shari]: unreachable: only made by recipes with unreachable inputs (cook_shari)",
	]))
	# Selling rice reconnects shari, but not the mill's outputs.
	var supplier: Array = JSON.parse_string(_base["supplier.json"])
	supplier.append({"id": "rice", "price": 12, "dest": "hatch"})
	db = _with({"crops.json": "[]", "supplier.json": JSON.stringify(supplier)})
	assert_eq(db.error_lines(), PackedStringArray([
		"items.json [paddy_rice]: unreachable: no species, crop, recipe or supplier offer provides it",
		"items.json [rice_bran]: unreachable: only made by recipes with unreachable inputs (mill_rice)",
	]))


func test_typed_accessors_and_lookups() -> void:
	var db: ContentDB = ContentDB.load_all()
	assert_true(db.species(&"salmon") is SpeciesDef)
	assert_null(db.species(&"tuna"), "unknown ids give null")
	assert_null(db.item(&"salmon_nigiri"), "tables are separate")
	var ids: Array[StringName] = []
	for d: DishDef in db.all_dishes():
		ids.append(d.id)
	assert_eq(ids, db.ids(&"dishes"), "lists come sorted by id")
	assert_eq(db.machines_for_group(&"nigiri")[0].id, &"nigiri_station")
	assert_eq(db.recipes_in_group(&"fillet")[0].id, &"fillet_salmon")
	assert_eq(db.recipes_using(db.species(&"salmon").harvest_item)[0].id, &"fillet_salmon", "a species' fillet recipe")
	assert_eq(db.recipes_making(&"rice")[0].id, &"mill_rice")
	var nigiri: Array[StringName] = []
	for d: DishDef in db.dishes_at_station(&"nigiri"):
		nigiri.append(d.id)
	assert_eq(nigiri, [&"salmon_nigiri"] as Array[StringName], "tamago_nigiri moved to K1 in M1-11")
	assert_true(db.dish(&"kappa_maki").has_tag(&"veg"))
	assert_true(ContentDB.new().is_valid(), "an empty database is valid and has a balance")
	assert_not_null(ContentDB.new().balance())


func test_same_data_same_fingerprint() -> void:
	var a: ContentDB = ContentDB.load_all()
	assert_eq(a.fingerprint, ContentDB.load_all().fingerprint)
	assert_ne(a.fingerprint, ContentDB.load_all(MIN_DIR).fingerprint)


func test_worlds_share_the_content_and_it_is_not_state() -> void:
	var world: SimWorld = SimWorld.new(5)
	assert_same(world.content, ContentDB.shared(), "a bare world gets the shared content")
	assert_same(SimWorld.create_default(5).content, ContentDB.shared())
	var custom: ContentDB = ContentDB.load_all(MIN_DIR)
	var with_custom: SimWorld = SimWorld.create_default(5, custom)
	assert_same(with_custom.content, custom, "create_default can take other content")
	assert_eq(with_custom.state_hash(), SimWorld.create_default(5).state_hash(), "content is not hashed")
	assert_false(world.to_dict().has("content"), "content is not saved")


func test_swapping_content_keeps_live_state() -> void:
	var world: SimWorld = SimWorld.create_default(9)
	for i: int in 200:
		world.step()
	var before: int = world.state_hash()
	world.content = ContentDB.load_all(MIN_DIR)   # what the F5 hot reload does
	assert_eq(world.state_hash(), before, "replacing the definitions doesn't touch state")
	world.step()
	assert_eq(world.tick, 201, "and the world keeps running")
