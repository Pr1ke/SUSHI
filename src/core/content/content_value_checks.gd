class_name ContentValueChecks
extends RefCounted
## Base of [ContentEntryReader]: the JSON object being read, the shared lists
## its errors and references go to, and the low-level value checks behind the
## reader's public field API. Not used on its own.

## The file being read, for example [code]species.json[/code].
var file: String = ""
## The entry label used in errors: its id, or [code]entry #N[/code].
var entry: String = ""
## The entry's id ([code]&""[/code] when missing or invalid). Set by [method ContentEntryReader.for_entry].
var id: StringName = &""
## The JSON object being read.
var data: Dictionary = {}

var _prefix: String = ""
var _errors: Array[ContentError]
var _refs: Array[ContentRef]
var _read_keys: Dictionary[String, bool] = {}


## A reader for [param p_data] whose errors and references go to the given
## shared lists. [param p_prefix] is the field path of a nested object.
func _init(p_file: String, p_entry: String, p_data: Dictionary, p_errors: Array[ContentError],
		p_refs: Array[ContentRef], p_prefix: String = "") -> void:
	file = p_file
	entry = p_entry
	data = p_data
	_errors = p_errors
	_refs = p_refs
	_prefix = p_prefix


## Records an error on [param field] (a name relative to this reader; empty for
## the entry itself).
func error(field: String, message: String) -> void:
	_errors.append(ContentError.new(file, entry, _path(field), message))


## True when the entry has [param field] (marks it as known).
func has(field: String) -> bool:
	_read_keys[field] = true
	return data.has(field)


# --- internals ----------------------------------------------------------------

func _path(field: String) -> String:
	return _prefix + field if not field.is_empty() else _prefix.trim_suffix(".")


func _require(field: String) -> bool:
	if has(field):
		return true
	error(field, "missing required field")
	return false


func _string(field: String, value: Variant, fallback: String) -> String:
	if typeof(value) != TYPE_STRING:
		error(field, "expected a string, got %s" % ContentText.describe(value))
		return fallback
	var text: String = str(value)
	if text.strip_edges().is_empty():
		error(field, "must not be empty")
		return fallback
	return text


func _bool(field: String, fallback: bool) -> bool:
	var value: Variant = data[field]
	if typeof(value) != TYPE_BOOL:
		error(field, "expected true or false, got %s" % ContentText.describe(value))
		return fallback
	return DataRead.as_bool(value)


func _number(path: String, value: Variant, fallback: float, min_value: float, max_value: float,
		min_exclusive: bool, whole: bool) -> float:
	var kind: String = "whole number" if whole else "number"
	if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
		_add(path, "expected a %s, got %s" % [kind, ContentText.describe(value)])
		return fallback
	var number: float = DataRead.as_float(value)
	if whole and number != floorf(number):
		_add(path, "expected a whole number, got %s" % ContentText.describe(value))
		return fallback
	if min_exclusive and number <= min_value:
		_add(path, "must be > %s, got %s" % [ContentText.format_number(min_value), ContentText.describe(value)])
		return fallback
	if number < min_value:
		_add(path, "must be >= %s, got %s" % [ContentText.format_number(min_value), ContentText.describe(value)])
		return fallback
	if number > max_value:
		_add(path, "must be <= %s, got %s" % [ContentText.format_number(max_value), ContentText.describe(value)])
		return fallback
	return number


func _id_value(path: String, value: Variant) -> StringName:
	if typeof(value) != TYPE_STRING:
		_add(path, "expected a string, got %s" % ContentText.describe(value))
		return &""
	var text: String = str(value)
	if not ContentText.is_valid_id(text):
		_add(path, "must be lower_snake_case (a-z, 0-9, _), got %s" % ContentText.describe(value))
		return &""
	return StringName(text)


func _enum(path: String, value: Variant, allowed: Array[StringName], fallback: StringName) -> StringName:
	var name: StringName = _id_value(path, value)
	if name.is_empty():
		return fallback
	if not allowed.has(name):
		var options: PackedStringArray = []
		for option: StringName in allowed:
			options.append(String(option))
		_add(path, "must be one of %s, got %s" % [", ".join(options), ContentText.describe(value)])
		return fallback
	return name


func _ref(path: String, value: Variant, table: StringName) -> StringName:
	var target: StringName = _id_value(path, value)
	if not target.is_empty():
		_refs.append(ContentRef.new(file, entry, path, table, target))
	return target


func _list_items(field: String, required: bool) -> Array:
	if not has(field):
		if required:
			error(field, "missing required field")
		return []
	if not (data[field] is Array):
		error(field, "expected an array, got %s" % ContentText.describe(data[field]))
		return []
	var items: Array = data[field]
	if required and items.is_empty():
		error(field, "must not be empty")
	return items


func _name_list(field: String, required: bool, allowed: Array[StringName], table: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	var items: Array = _list_items(field, required)
	for i: int in items.size():
		var path: String = "%s[%d]" % [_path(field), i]
		var value: StringName
		if not table.is_empty():
			value = _ref(path, items[i], table)
		elif not allowed.is_empty():
			value = _enum(path, items[i], allowed, &"")
		else:
			value = _id_value(path, items[i])
		_append_unique(out, value, "%s[%d]" % [field, i])
	return out


func _append_unique(out: Array[StringName], value: StringName, field: String) -> void:
	if value.is_empty():
		return
	if out.has(value):
		error(field, "%s is listed twice" % ContentText.describe(String(value)))
		return
	out.append(value)


func _add(path: String, message: String) -> void:
	_errors.append(ContentError.new(file, entry, path, message))
