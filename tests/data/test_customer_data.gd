extends GutTest
## M1-10: the [code]customers[/code] section of data/balance.json reads into
## BalanceDef.customers (CustomerTuning): every field, the arrival strengths and
## the satisfaction weights (which must sum to 1), plus the seat data of
## BuildingDef (seat_kind, seat_tiles) and its validation errors.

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


# --- tuning ----------------------------------------------------------------------

func test_the_customers_section_reads_every_field() -> void:
	var t: CustomerTuning = ContentDB.load_all().balance().customers
	assert_eq(t.arrival_strength[&"light"], 0.4)
	assert_eq(t.arrival_strength[&"normal"], 0.8)
	assert_eq(t.arrival_strength[&"strong"], 1.0)
	assert_eq(t.arrival_off_peak, 0.2)
	assert_eq(t.max_customers, 200)
	assert_eq(t.queue_tiles, 8)
	assert_eq(t.walk_tiles_per_min, 1.33)
	assert_eq(t.order_minutes, 1.0)
	assert_eq(t.serve_wait_max_minutes, 45.0)
	assert_eq(t.eat_minutes, 12.0)
	assert_eq(t.max_stay_minutes, 120.0)
	assert_eq(t.impatient_at, 0.3)
	assert_eq(t.review_chance, 0.5)
	assert_eq(t.reviews_kept, 100)
	assert_eq(t.wait_grace_minutes, 10.0)
	assert_eq(t.variety_full_dishes, 12)
	assert_eq(t.seat_mismatch, 0.6)
	assert_eq(t.sold_out_penalty, 15.0)
	assert_eq(t.like_weight, 2.0)
	assert_eq(t.satisfaction_weights[&"wait"], 0.3)
	assert_eq(t.satisfaction_weights[&"quality"], 0.25)
	assert_eq(t.satisfaction_weights[&"freshness"], 0.15)
	assert_eq(t.satisfaction_weights[&"price"], 0.15)
	assert_eq(t.satisfaction_weights[&"variety"], 0.05)
	assert_eq(t.satisfaction_weights[&"seat"], 0.1)


func test_weights_that_do_not_sum_to_one_are_an_error() -> void:
	var sections: Array = JSON.parse_string(_base["balance.json"])
	for section: Dictionary in sections:
		if str(section.get("id")) == "customers":
			var weights: Dictionary = section["satisfaction_weights"]
			weights["wait"] = 0.9
	var db: ContentDB = _with({"balance.json": JSON.stringify(sections)})
	var found: bool = false
	for line: String in db.error_lines():
		if line.contains("customers") and line.contains("sum to 1"):
			found = true
	assert_true(found, "weights not summing to 1 report an error\n%s" % "\n".join(db.error_lines()))


func test_a_missing_arrival_strength_key_is_an_error() -> void:
	var sections: Array = JSON.parse_string(_base["balance.json"])
	for section: Dictionary in sections:
		if str(section.get("id")) == "customers":
			var strengths: Dictionary = section["arrival_strength"]
			strengths.erase("normal")
	var db: ContentDB = _with({"balance.json": JSON.stringify(sections)})
	var found: bool = false
	for line: String in db.error_lines():
		if line.contains("arrival_strength.normal"):
			found = true
	assert_true(found, "a missing strength key reports an error\n%s" % "\n".join(db.error_lines()))


# --- seat data -------------------------------------------------------------------

func test_the_shack_seating_buildings_carry_seat_data() -> void:
	var db: ContentDB = ContentDB.load_all()
	var counter: BuildingDef = db.building(&"counter")
	assert_eq(counter.seat_kind, &"counter")
	assert_eq(counter.seat_tiles, [Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1)])
	var table: BuildingDef = db.building(&"table_2")
	assert_eq(table.seat_kind, &"table")
	assert_eq(table.seat_tiles, [Vector2i(0, 0), Vector2i(2, 0)])


func test_a_seating_building_without_seat_tiles_is_an_error() -> void:
	var entries: Array[Dictionary] = []
	entries.append({"id": "bad_counter", "name": "Bad counter", "kind": "seating", "category": "restaurant",
			"size": [2, 2], "seats": 2, "seat_kind": "counter", "unlock": "start"})
	var db: ContentDB = GridTestSupport.content_with_buildings(entries)
	var found: bool = false
	for e: ContentError in db.errors:
		if e.field == "seat_tiles":
			found = true
	assert_true(found, "a seating building without seat_tiles reports an error\n%s" % "\n".join(db.error_lines()))


func test_a_seat_tile_outside_the_size_is_an_error() -> void:
	var entries: Array[Dictionary] = []
	entries.append({"id": "odd_counter", "name": "Odd counter", "kind": "seating", "category": "restaurant",
			"size": [2, 2], "seats": 2, "seat_kind": "counter", "unlock": "start",
			"seat_tiles": [{"at": [0, 1]}, {"at": [1, 5]}]})
	var db: ContentDB = GridTestSupport.content_with_buildings(entries)
	var found: bool = false
	for e: ContentError in db.errors:
		if e.field.begins_with("seat_tiles") and e.message.contains("inside"):
			found = true
	assert_true(found, "a tile outside the size reports an error\n%s" % "\n".join(db.error_lines()))


func test_more_seat_tiles_than_seats_is_an_error() -> void:
	var entries: Array[Dictionary] = []
	entries.append({"id": "wide_counter", "name": "Wide counter", "kind": "seating", "category": "restaurant",
			"size": [3, 2], "seats": 2, "seat_kind": "counter", "unlock": "start",
			"seat_tiles": [{"at": [0, 1]}, {"at": [1, 1]}, {"at": [2, 1]}]})
	var db: ContentDB = GridTestSupport.content_with_buildings(entries)
	var found: bool = false
	for e: ContentError in db.errors:
		if e.field == "seat_tiles":
			found = true
	assert_true(found, "more tiles than seats reports an error\n%s" % "\n".join(db.error_lines()))


func test_seat_data_on_a_non_seating_building_is_an_error() -> void:
	var entries: Array[Dictionary] = []
	entries.append({"id": "odd_shelf", "name": "Odd shelf", "kind": "storage", "category": "farm",
			"size": [1, 1], "storage": "ambient", "capacity": 4, "cost": 100, "unlock": "start",
			"seat_kind": "counter", "seat_tiles": [{"at": [0, 0]}]})
	var db: ContentDB = GridTestSupport.content_with_buildings(entries)
	var found: bool = false
	for e: ContentError in db.errors:
		if e.field == "seat_kind" or e.field == "seat_tiles":
			found = true
	assert_true(found, "seat data on a storage building reports an error\n%s" % "\n".join(db.error_lines()))
