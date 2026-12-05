class_name DataRead
extends RefCounted
## Typed readers for JSON-shaped data (saves, command logs, content files).
##
## Values from [method Dictionary.get] are Variants; passing them straight to
## [code]int()[/code] or to a typed parameter raises the project's
## [code]unsafe_*[/code] warnings. These helpers convert without warnings and
## tolerate the shapes a JSON round trip produces (every number becomes a float):
## [codeblock]
## tick = DataRead.as_int(data.get("tick"))
## var args: Dictionary = DataRead.as_dict(data.get("args"))
## [/codeblock]


## An int from an int, a float (truncated), a bool or a decimal string (used for
## 64-bit values such as seeds); [param fallback] otherwise.
static func as_int(value: Variant, fallback: int = 0) -> int:
	match typeof(value):
		TYPE_INT:
			return value
		TYPE_FLOAT:
			var number: float = value
			return int(number)
		TYPE_BOOL:
			var flag: bool = value
			return 1 if flag else 0
		TYPE_STRING, TYPE_STRING_NAME:
			var text: String = str(value)
			if text.is_valid_int():
				return text.to_int()
	return fallback


## A float from a float or an int; [param fallback] otherwise.
static func as_float(value: Variant, fallback: float = 0.0) -> float:
	match typeof(value):
		TYPE_FLOAT:
			return value
		TYPE_INT:
			var number: int = value
			return float(number)
	return fallback


## A bool from a bool; [param fallback] otherwise.
static func as_bool(value: Variant, fallback: bool = false) -> bool:
	if typeof(value) == TYPE_BOOL:
		return value
	return fallback


## A String from a String or StringName; [param fallback] otherwise.
static func as_string(value: Variant, fallback: String = "") -> String:
	if typeof(value) == TYPE_STRING or typeof(value) == TYPE_STRING_NAME:
		return str(value)
	return fallback


## A StringName from a String or StringName; [param fallback] otherwise.
static func as_string_name(value: Variant, fallback: StringName = &"") -> StringName:
	if typeof(value) == TYPE_STRING or typeof(value) == TYPE_STRING_NAME:
		return StringName(str(value))
	return fallback


## [param value] when it is a Dictionary, otherwise an empty one.
static func as_dict(value: Variant) -> Dictionary:
	if value is Dictionary:
		return value
	return {}


## [param value] when it is an Array, otherwise an empty one.
static func as_array(value: Variant) -> Array:
	if value is Array:
		return value
	return []
