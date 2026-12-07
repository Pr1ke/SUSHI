extends GutTest
## ExactFloat (M1-03): bit-exact save form for accumulated floats.


func test_values_round_trip_through_json_bit_exactly() -> void:
	var values: PackedFloat64Array = PackedFloat64Array()
	var x: float = 0.0
	for i: int in 15093:
		x += 0.12
	values.append(x)
	values.append(1.0 / 3.0)
	values.append(-0.0)
	values.append(1e300)
	var text: String = JSON.stringify({"v": ExactFloat.encode_array(values), "s": ExactFloat.encode(x)}, "", false, true)
	var back: Dictionary = DataRead.as_dict(JSON.parse_string(text))
	assert_eq(ExactFloat.decode_array(back.get("v"), 4), values)
	assert_eq(ExactFloat.decode(back.get("s")), x)


func test_plain_numbers_are_still_read() -> void:
	assert_eq(ExactFloat.decode_array([1, 2.5], 3), PackedFloat64Array([1.0, 2.5, 0.0]), "padded to n")
	assert_eq(ExactFloat.decode(4.5), 4.5)
	assert_eq(ExactFloat.decode(null, 7.0), 7.0)
