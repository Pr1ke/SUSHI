class_name Canonical
extends RefCounted
## The canonical text form of serialized state, and the hash built from it
## ([method SimWorld.state_hash]).
##
## Two values that mean the same state give the same text, however they were
## built: dictionary keys are written as sorted Strings (so insertion order and
## int-vs-String keys don't matter), StringNames become Strings, packed arrays
## become arrays, and floats with an integral value become ints. That last rule
## makes the hash survive a JSON round trip, which turns every number into a float.
##
## [method SimWorld.to_dict] and every [code]save_state()[/code] must return
## JSON-safe data: null, bool, int, float, String, StringName, Array, packed
## arrays and Dictionary. Anything else is reported as an error.

## Largest float whose integer value is exact (2^53).
const MAX_EXACT_FLOAT_INT: float = 9007199254740992.0


## [param value] rewritten into canonical form (see the class description).
static func normalize(value: Variant) -> Variant:
	match typeof(value):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_STRING:
			return value
		TYPE_STRING_NAME:
			return str(value)
		TYPE_FLOAT:
			var number: float = value
			return _normalize_float(number)
		TYPE_DICTIONARY:
			var dict: Dictionary = value
			return _normalize_dict(dict)
		TYPE_ARRAY, TYPE_PACKED_BYTE_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY, \
				TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_STRING_ARRAY:
			var items: Array = []
			for item: Variant in value:
				items.append(normalize(item))
			return items
	push_error("Canonical: %s values are not JSON-safe; convert them in to_dict()/save_state()"
			% type_string(typeof(value)))
	return var_to_str(value)


## The canonical text of [param value]: compact JSON of [method normalize], with
## floats at full precision.
static func to_text(value: Variant) -> String:
	return JSON.stringify(normalize(value), "", false, true)


## A 64-bit hash of [method to_text] (the first 8 bytes of its SHA-256).
static func hash64(value: Variant) -> int:
	return to_text(value).sha256_buffer().decode_s64(0)


static func _normalize_float(value: float) -> Variant:
	if is_nan(value):
		return "nan"
	if is_inf(value):
		return "inf" if value > 0.0 else "-inf"
	if value == floorf(value) and absf(value) <= MAX_EXACT_FLOAT_INT:
		return int(value)
	return value


static func _normalize_dict(value: Dictionary) -> Dictionary:
	var by_key: Dictionary[String, Variant] = {}
	for key: Variant in value:
		var text: String = str(normalize(key))
		if by_key.has(text):
			push_error("Canonical: two keys both read as '%s'" % text)
		by_key[text] = value[key]
	var keys: Array[String] = []
	for text: String in by_key:
		keys.append(text)
	keys.sort()
	var result: Dictionary = {}
	for text: String in keys:
		result[text] = normalize(by_key[text])
	return result
