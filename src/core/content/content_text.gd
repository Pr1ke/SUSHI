class_name ContentText
extends RefCounted
## Small text helpers shared by the content loader and validator: the id format
## and how JSON values are shown in error messages.

## Lower-case snake_case: what every id, key and enum value must look like.
const ID_PATTERN: String = "^[a-z][a-z0-9_]*$"

static var _id_regex: RegEx = null


## True when [param text] is a valid id ([constant ID_PATTERN]).
static func is_valid_id(text: String) -> bool:
	if _id_regex == null:
		_id_regex = RegEx.create_from_string(ID_PATTERN)
	return _id_regex.search(text) != null


## A short readable form of a JSON value for messages: strings quoted, whole
## numbers without decimals, containers by kind.
static func describe(value: Variant) -> String:
	match typeof(value):
		TYPE_NIL:
			return "null"
		TYPE_STRING, TYPE_STRING_NAME:
			return "\"%s\"" % str(value)
		TYPE_FLOAT, TYPE_INT:
			return format_number(DataRead.as_float(value))
		TYPE_BOOL:
			return "true" if DataRead.as_bool(value) else "false"
		TYPE_ARRAY:
			return "an array"
		TYPE_DICTIONARY:
			return "an object"
	return type_string(typeof(value))


## [param number] without a trailing [code].0[/code] when it is whole.
static func format_number(number: float) -> String:
	if is_finite(number) and number == floorf(number) and absf(number) < 1e15:
		return str(int(number))
	return str(number)



## Minutes after midnight of a [code]"HH:MM"[/code] string between 00:00 and
## 24:00, or -1 when [param value] isn't one.
static func parse_time_of_day(value: Variant) -> int:
	var parts: PackedStringArray = DataRead.as_string(value).split(":")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int() or parts[1].length() != 2:
		return -1
	var hours: int = parts[0].to_int()
	var minutes: int = parts[1].to_int()
	if hours < 0 or minutes < 0 or minutes >= 60 or hours * 60 + minutes > 24 * 60:
		return -1
	return hours * 60 + minutes
