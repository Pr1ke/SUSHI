class_name ExactFloat
extends RefCounted
## Floats that survive a save exactly (added in M1-01).
##
## Godot 4.7's text-to-float parsing (used by [JSON]) is not correctly rounded:
## [code]JSON.stringify(x, "", false, true)[/code] writes the shortest exact text,
## but parsing it back can land one bit off for some values (for example
## 0.0006724490187090986), which breaks the save round trip's [code]state_hash[/code]
## equality. Sim state with free-running floats should write them with
## [method write] and read them with [method read]:
## [codeblock]
## return {"oxygen": ExactFloat.write(oxygen)}          # save_state / to_dict
## oxygen = ExactFloat.read(data.get("oxygen"))         # load_state / from_dict
## [/codeblock]
## A float whose text parses back exactly (most of them, and every "nice" number)
## stays a plain JSON number; the rest become a string [code]"f64:<bits>"[/code]
## holding the IEEE-754 bit pattern as a decimal integer.

## Prefix of the bit-pattern form.
const PREFIX: String = "f64:"


## [param x] as a plain number when its JSON text reads back exactly, otherwise
## as [code]"f64:<bits>"[/code].
static func write(x: float) -> Variant:
	if is_finite(x):
		var back: float = DataRead.as_float(JSON.parse_string(JSON.stringify(x, "", false, true)), NAN)
		if back == x:
			return x
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(8)
	bytes.encode_double(0, x)
	return PREFIX + str(bytes.decode_s64(0))


## Reads a value written by [method write] (or any plain number);
## [param fallback] for anything else.
static func read(value: Variant, fallback: float = 0.0) -> float:
	if value is String:
		var text: String = value
		if text.begins_with(PREFIX) and text.substr(PREFIX.length()).is_valid_int():
			var bytes: PackedByteArray = PackedByteArray()
			bytes.resize(8)
			bytes.encode_s64(0, text.substr(PREFIX.length()).to_int())
			return bytes.decode_double(0)
		return fallback
	return DataRead.as_float(value, fallback)
