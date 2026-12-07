class_name ExactFloat
extends RefCounted
## Bit-exact save form for floats that accumulate tick by tick (growth timers,
## water levels...).
##
## Godot 4.7's JSON parser is not correctly rounded: a float written with
## [code]full_precision[/code] (17 digits) can come back one ULP off, for
## example [code]1811.1600000000458[/code] reads back as
## [code]...456[/code]. That breaks "save, load, same state hash" for any
## system whose state holds such values. Saving them as the hex of their 8
## bytes round-trips exactly:
## [codeblock]
## return {"water": ExactFloat.encode_array(water)}          # save_state
## water = ExactFloat.decode_array(data.get("water"), n)     # load_state
## [/codeblock]
## Plain numbers (old saves, hand-written fixtures) are still accepted when
## decoding. Same machine and build only, like the rest of determinism (TECH §3.7).


## [param values] as one hex string (8 bytes per value).
static func encode_array(values: PackedFloat64Array) -> String:
	return values.to_byte_array().hex_encode()


## The array written by [method encode_array], resized to [param n] (padded
## with 0). Also reads a plain JSON array of numbers.
static func decode_array(value: Variant, n: int) -> PackedFloat64Array:
	var out: PackedFloat64Array = PackedFloat64Array()
	if typeof(value) == TYPE_STRING:
		var text: String = value
		out = text.hex_decode().to_float64_array()
	else:
		for item: Variant in DataRead.as_array(value):
			out.append(DataRead.as_float(item))
	out.resize(n)
	return out


## [param value] as a hex string.
static func encode(value: float) -> String:
	return encode_array(PackedFloat64Array([value]))


## The float written by [method encode] (or a plain number); [param fallback]
## otherwise.
static func decode(value: Variant, fallback: float = 0.0) -> float:
	if typeof(value) == TYPE_STRING:
		var values: PackedFloat64Array = decode_array(value, 1)
		return values[0]
	return DataRead.as_float(value, fallback)
