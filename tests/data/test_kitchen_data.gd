extends GutTest
## M1-11: the [code]kitchen[/code] section of data/balance.json reads into
## BalanceDef.kitchen (KitchenTuning) with every field of design §2, the new
## MachineDef fields (operator_role, operator_minutes) read with their defaults
## and errors, and the M1 menu without tamago_nigiri.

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


func test_kitchen_section_reads_every_field() -> void:
	var db: ContentDB = ContentDB.load_all()
	var k: KitchenTuning = db.balance().kitchen
	assert_eq(k.pass_slots, 6)
	assert_eq(k.start_clean_plates, 24)
	assert_eq(k.wash_minutes_per_plate, 0.5)
	assert_eq(k.wash_batch, 6)
	assert_eq(k.clear_batch, 4)
	assert_eq(k.station_stock_units, 10)
	assert_eq(k.shari_target, 20)
	assert_eq(k.prep_lead_minutes, 60)
	assert_eq(k.pass_stale_minutes, 15.0)
	assert_eq(k.pass_waste_minutes, 45.0)
	assert_eq(k.cook_skill_quality_step, 0.05)
	assert_eq(k.station_tier_quality, 1.0)
	assert_eq(k.waste_bin_crates, 2)


func test_the_min_fixture_has_the_kitchen_section() -> void:
	var db: ContentDB = ContentDB.load_all(MIN_DIR)
	assert_true(db.is_valid(), ", ".join(db.error_lines()))
	assert_eq(db.balance().kitchen.pass_slots, 6)


func test_machine_operator_fields_defaults() -> void:
	var db: ContentDB = ContentDB.load_all()
	var mill: MachineDef = db.machine(&"rice_mill")
	assert_eq(mill.operator_role, &"processor", "the default role")
	assert_eq(mill.operator_minutes, mill.minutes, "the default is the whole batch")
	assert_eq(db.machine(&"rice_cooker").operator_role, &"cook")
	assert_eq(db.machine(&"nigiri_station").operator_role, &"cook")
	assert_eq(db.machine(&"maki_station").operator_role, &"cook")


func _machine_with(field: String, value: Variant) -> ContentDB:
	var machines: Array = JSON.parse_string(_base["machines.json"])
	for entry: Dictionary in machines:
		if str(entry.get("id")) == "rice_mill":
			if value == null:
				entry.erase(field)
			else:
				entry[field] = value
	var db: ContentDB = _with({"machines.json": JSON.stringify(machines)})
	return db


func test_a_bad_operator_role_is_reported() -> void:
	var db: ContentDB = _machine_with("operator_role", "astronaut")
	var matching: int = 0
	for line: String in db.error_lines():
		if line.contains("machines.json [rice_mill] operator_role"):
			matching += 1
	assert_eq(matching, 1)
	assert_false(db.is_valid())
	var bad_role: ContentDB = _machine_with("operator_role", "owner")
	assert_false(bad_role.is_valid(), "the Owner is not a machine role")


func test_operator_minutes_bounds() -> void:
	var over: ContentDB = _machine_with("operator_minutes", 60.0)
	var matching: int = 0
	for line: String in over.error_lines():
		if line.contains("machines.json [rice_mill] operator_minutes"):
			matching += 1
	assert_eq(matching, 1)
	assert_false(over.is_valid(), "operator_minutes may not exceed minutes")
	var zero: ContentDB = _machine_with("operator_minutes", 0.0)
	var zero_lines: int = 0
	for line: String in zero.error_lines():
		if line.contains("machines.json [rice_mill] operator_minutes"):
			zero_lines += 1
	assert_eq(zero_lines, 1, "operator_minutes must be > 0")


func test_the_m1_menu_has_no_tamago() -> void:
	var db: ContentDB = ContentDB.load_all()
	assert_eq(db.ids(&"dishes"), [&"kappa_maki", &"salmon_nigiri"] as Array[StringName])
	var nigiri: Array[StringName] = []
	for d: DishDef in db.dishes_at_station(&"nigiri"):
		nigiri.append(d.id)
	assert_eq(nigiri, [&"salmon_nigiri"] as Array[StringName])
