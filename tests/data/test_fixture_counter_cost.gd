extends GutTest
## M1-10: the fixture counter needs a price (Placement.check_cost refuses
## buildings without one); a price is a content number and belongs in the fixture.

const MIN_DIR: String = "res://tests/fixtures/content_min"


func test_the_fixture_counter_has_a_price() -> void:
    var db: ContentDB = ContentDB.load_all(MIN_DIR)
    var counter: BuildingDef = db.building(&"counter")
    assert_not_null(counter)
    assert_true(counter.has_cost(), "the fixture counter is buildable")
