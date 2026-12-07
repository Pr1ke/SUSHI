extends GutTest
## ExactFloat (M1-01): floats survive a JSON round trip bit for bit, even the
## ones Godot's text parser reads back one bit off.


func _round_trip(x: float) -> float:
	var text: String = JSON.stringify({"v": ExactFloat.write(x)}, "", false, true)
	var back: Dictionary = DataRead.as_dict(JSON.parse_string(text))
	return ExactFloat.read(back.get("v"))


func test_awkward_floats_round_trip_exactly() -> void:
	var values: Array[float] = [1e-9 / 3.0, 0.1 + 0.2, 1.0 / 3.0, 12.194907464042078, -7.25, 0.0, 1e300]
	var x: float = 0.001
	for i: int in 200:
		x = x * 1.37 + 0.000123
		values.append(x)
		values.append(1.0 / x)
	for v: float in values:
		assert_eq(_round_trip(v), v, "%s" % v)


func test_nice_numbers_stay_plain_numbers() -> void:
	assert_eq(typeof(ExactFloat.write(0.5)), TYPE_FLOAT)
	assert_eq(typeof(ExactFloat.write(36.12)), TYPE_FLOAT)
	assert_eq(typeof(ExactFloat.write(1e-9 / 3.0)), TYPE_STRING, "this one doesn't parse back exactly in 4.7")


func test_reading_plain_numbers_and_junk() -> void:
	assert_eq(ExactFloat.read(3), 3.0)
	assert_eq(ExactFloat.read(2.5), 2.5)
	assert_eq(ExactFloat.read("nonsense", 4.0), 4.0)
	assert_eq(ExactFloat.read(null, 1.5), 1.5)
