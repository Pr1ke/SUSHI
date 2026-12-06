class_name ContentEntryReader
extends RefCounted
## Reads one JSON object of a content file into typed values. Every problem
## becomes a [ContentError] (with file, entry and field) and the read returns a
## fallback, so loading carries on and collects all errors at once.
##
## Definitions read their fields through it:
## [codeblock]
## def.grow_days = r.req_float("grow_days", 0.0, INF, true)   # required, > 0
## def.capacity = r.req_int("capacity", 1)                     # required, >= 1
## def.water = r.req_enum("water", [&"fresh", &"brackish", &"salt"])
## def.feed_item = r.opt_ref("feed_item", &"items")            # checked later
## r.finish()                                                  # flags unknown fields
## [/codeblock]
## Keys starting with [code]_[/code] are comments and are ignored. Nested objects
## are read with [method object] / [method objects], which return readers whose
## field paths carry the prefix ([code]inputs[1].qty[/code]).

## Lower-case snake_case: what every id and enum value must look like.
const ID_PATTERN: String = "^[a-z][a-z0-9_]*$"

## The file being read, for example [code]species.json[/code].
var file: String = ""
## The entry label used in errors: its id, or [code]entry #N[/code].
var entry: String = ""
## The entry's id ([code]&""[/code] when missing or invalid). Set by [method for_entry].
var id: StringName = &""
## The JSON object being read.
var data: Dictionary = {}

var _prefix: String = ""
var _errors: Array[ContentError]
var _refs: Array[ContentRef]
var _read_keys: Dictionary[String, bool] = {}

static var _id_regex: RegEx = null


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


## A reader for the top-level entry at [param index] (0-based) of [param p_file].
## Reads and checks its [code]id[/code] (required, lower_snake_case).
static func for_entry(p_file: String, index: int, p_data: Dictionary, p_errors: Array[ContentError],
		p_refs: Array[ContentRef]) -> ContentEntryReader:
	var r: ContentEntryReader = ContentEntryReader.new(p_file, "entry #%d" % (index + 1), p_data, p_errors, p_refs)
	var raw: String = r.req_string("id")
	if raw.is_empty():
		return r
	if not is_valid_id(raw):
		r.error("id", "must be lower_snake_case (a-z, 0-9, _), got %s" % describe(raw))
		return r
	r.id = StringName(raw)
	r.entry = raw
	return r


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


## Records an error on [param field] (a name relative to this reader; empty for
## the entry itself).
func error(field: String, message: String) -> void:
	_errors.append(ContentError.new(file, entry, _path(field), message))


## True when the entry has [param field] (marks it as known).
func has(field: String) -> bool:
	_read_keys[field] = true
	return data.has(field)


## Records an error for every key that no read asked for (likely a typo).
## Keys starting with [code]_[/code] are comments.
func finish() -> void:
	var keys: Array[String] = []
	for key: Variant in data:
		var text: String = str(key)
		if not text.begins_with("_") and not _read_keys.has(text):
			keys.append(text)
	keys.sort()
	for text: String in keys:
		error(text, "unknown field")


# --- strings ------------------------------------------------------------------

## A required non-empty string.
func req_string(field: String) -> String:
	if not _require(field):
		return ""
	return _string(field, data[field], "")


## An optional string; [param fallback] when absent.
func opt_string(field: String, fallback: String = "") -> String:
	if not has(field):
		return fallback
	return _string(field, data[field], fallback)


# --- numbers ------------------------------------------------------------------

## A required whole number in [param min_value]..[param max_value].
func req_int(field: String, min_value: int = -2147483648, max_value: int = 2147483647) -> int:
	if not _require(field):
		return maxi(min_value, 0)
	return int(_number(_path(field), data[field], maxi(min_value, 0), min_value, max_value, false, true))


## An optional whole number; [param fallback] when absent.
func opt_int(field: String, fallback: int, min_value: int = -2147483648, max_value: int = 2147483647) -> int:
	if not has(field):
		return fallback
	return int(_number(_path(field), data[field], fallback, min_value, max_value, false, true))


## A required number in [param min_value]..[param max_value]; with
## [param min_exclusive] it must be strictly above [param min_value].
func req_float(field: String, min_value: float = -INF, max_value: float = INF, min_exclusive: bool = false) -> float:
	if not _require(field):
		return 0.0
	return _number(_path(field), data[field], 0.0, min_value, max_value, min_exclusive, false)


## An optional number; [param fallback] when absent.
func opt_float(field: String, fallback: float, min_value: float = -INF, max_value: float = INF,
		min_exclusive: bool = false) -> float:
	if not has(field):
		return fallback
	return _number(_path(field), data[field], fallback, min_value, max_value, min_exclusive, false)


# --- booleans and enums -------------------------------------------------------

## A required [code]true[/code]/[code]false[/code].
func req_bool(field: String) -> bool:
	if not _require(field):
		return false
	return _bool(field, false)


## An optional [code]true[/code]/[code]false[/code]; [param fallback] when absent.
func opt_bool(field: String, fallback: bool) -> bool:
	if not has(field):
		return fallback
	return _bool(field, fallback)


## A required string that must be one of [param allowed].
func req_enum(field: String, allowed: Array[StringName]) -> StringName:
	if not _require(field):
		return &""
	return _enum(_path(field), data[field], allowed, &"")


## An optional enum value; [param fallback] when absent.
func opt_enum(field: String, allowed: Array[StringName], fallback: StringName) -> StringName:
	if not has(field):
		return fallback
	return _enum(_path(field), data[field], allowed, fallback)


## A list of enum values (each one of [param allowed], no repeats). Required
## lists must have at least one value.
func enum_list(field: String, allowed: Array[StringName], required: bool) -> Array[StringName]:
	var out: Array[StringName] = []
	var items: Array = _list_items(field, required)
	for i: int in items.size():
		var value: StringName = _enum("%s[%d]" % [_path(field), i], items[i], allowed, &"")
		_append_unique(out, value, "%s[%d]" % [field, i])
	return out


## An optional list of free-form tags (lower_snake_case strings, no repeats).
func tag_list(field: String) -> Array[StringName]:
	var out: Array[StringName] = []
	var items: Array = _list_items(field, false)
	for i: int in items.size():
		var value: StringName = _id_value("%s[%d]" % [_path(field), i], items[i])
		_append_unique(out, value, "%s[%d]" % [field, i])
	return out


## A required lower_snake_case name that is not an id of another table (a
## recipe group, a station).
func req_key(field: String) -> StringName:
	if not _require(field):
		return &""
	return _id_value(_path(field), data[field])


## An optional lower_snake_case name; [code]&""[/code] when absent.
func opt_key(field: String) -> StringName:
	if not has(field):
		return &""
	return _id_value(_path(field), data[field])


# --- references -----------------------------------------------------------------

## A required id of an entry in [param table] (resolved after loading).
func req_ref(field: String, table: StringName) -> StringName:
	if not _require(field):
		return &""
	return _ref(_path(field), data[field], table)


## An optional reference; [code]&""[/code] when absent.
func opt_ref(field: String, table: StringName) -> StringName:
	if not has(field):
		return &""
	return _ref(_path(field), data[field], table)


## A list of ids in [param table] (no repeats).
func ref_list(field: String, table: StringName, required: bool) -> Array[StringName]:
	var out: Array[StringName] = []
	var items: Array = _list_items(field, required)
	for i: int in items.size():
		var value: StringName = _ref("%s[%d]" % [_path(field), i], items[i], table)
		_append_unique(out, value, "%s[%d]" % [field, i])
	return out


## An object whose keys are ids in [param table] and whose values are whole
## numbers in [param min_value]..[param max_value].
func ref_int_map(field: String, table: StringName, min_value: int, max_value: int) -> Dictionary[StringName, int]:
	var out: Dictionary[StringName, int] = {}
	if not has(field):
		return out
	if not (data[field] is Dictionary):
		error(field, "expected an object, got %s" % describe(data[field]))
		return out
	var map: Dictionary = data[field]
	for key: Variant in map:
		var path: String = "%s.%s" % [_path(field), str(key)]
		var target: StringName = _ref(path, str(key), table)
		if target.is_empty():
			continue
		out[target] = int(_number(path, map[key], 0.0, min_value, max_value, false, true))
	return out


## The [code]unlock[/code] field (required): [code]"start"[/code] or the id of a
## research node.
func req_unlock() -> StringName:
	if not _require("unlock"):
		return &"start"
	var value: Variant = data["unlock"]
	if DataRead.as_string(value) == "start":
		return &"start"
	return _ref(_path("unlock"), value, &"research")


# --- shapes -------------------------------------------------------------------

## An optional [code][width, height][/code] footprint in tiles;
## [param fallback] when absent.
func opt_size(field: String, fallback: Vector2i) -> Vector2i:
	if not has(field):
		return fallback
	var items: Array = DataRead.as_array(data[field])
	if not (data[field] is Array) or items.size() != 2:
		error(field, "expected [width, height], got %s" % describe(data[field]))
		return fallback
	var w: int = int(_number("%s[0]" % _path(field), items[0], 1.0, 1.0, 64.0, false, true))
	var h: int = int(_number("%s[1]" % _path(field), items[1], 1.0, 1.0, 64.0, false, true))
	return Vector2i(w, h)


## A required time of day [code]"HH:MM"[/code] (00:00 to 24:00) in minutes after
## midnight, or -1 when it is missing or invalid.
func req_time_of_day(field: String) -> int:
	if not _require(field):
		return -1
	var text: String = DataRead.as_string(data[field])
	var parts: PackedStringArray = text.split(":")
	if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int() and parts[1].length() == 2:
		var minutes: int = parts[0].to_int() * 60 + parts[1].to_int()
		if parts[0].to_int() >= 0 and parts[1].to_int() < 60 and minutes <= 24 * 60:
			return minutes
	error(field, "expected a time \"HH:MM\" between 00:00 and 24:00, got %s" % describe(data[field]))
	return -1


## A nested object as a reader (field paths prefixed with [param field]), or
## null when it is absent (an error too when [param required]) or not an object.
func object(field: String, required: bool) -> ContentEntryReader:
	if not has(field):
		if required:
			error(field, "missing required field")
		return null
	if not (data[field] is Dictionary):
		error(field, "expected an object, got %s" % describe(data[field]))
		return null
	var nested: Dictionary = data[field]
	return ContentEntryReader.new(file, entry, nested, _errors, _refs, _path(field) + ".")


## A list of objects, one reader each (paths like [code]inputs[1].[/code]).
## Required lists must have at least one object.
func objects(field: String, required: bool) -> Array[ContentEntryReader]:
	var out: Array[ContentEntryReader] = []
	var items: Array = _list_items(field, required)
	for i: int in items.size():
		var path: String = "%s[%d]" % [_path(field), i]
		if not (items[i] is Dictionary):
			_errors.append(ContentError.new(file, entry, path, "expected an object, got %s" % describe(items[i])))
			continue
		var nested: Dictionary = items[i]
		out.append(ContentEntryReader.new(file, entry, nested, _errors, _refs, path + "."))
	return out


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
		error(field, "expected a string, got %s" % describe(value))
		return fallback
	var text: String = str(value)
	if text.strip_edges().is_empty():
		error(field, "must not be empty")
		return fallback
	return text


func _bool(field: String, fallback: bool) -> bool:
	var value: Variant = data[field]
	if typeof(value) != TYPE_BOOL:
		error(field, "expected true or false, got %s" % describe(value))
		return fallback
	return DataRead.as_bool(value)


func _number(path: String, value: Variant, fallback: float, min_value: float, max_value: float,
		min_exclusive: bool, whole: bool) -> float:
	var kind: String = "whole number" if whole else "number"
	if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
		_add(path, "expected a %s, got %s" % [kind, describe(value)])
		return fallback
	var number: float = DataRead.as_float(value)
	if whole and number != floorf(number):
		_add(path, "expected a whole number, got %s" % describe(value))
		return fallback
	if min_exclusive and number <= min_value:
		_add(path, "must be > %s, got %s" % [format_number(min_value), describe(value)])
		return fallback
	if number < min_value:
		_add(path, "must be >= %s, got %s" % [format_number(min_value), describe(value)])
		return fallback
	if number > max_value:
		_add(path, "must be <= %s, got %s" % [format_number(max_value), describe(value)])
		return fallback
	return number


func _id_value(path: String, value: Variant) -> StringName:
	if typeof(value) != TYPE_STRING:
		_add(path, "expected a string, got %s" % describe(value))
		return &""
	var text: String = str(value)
	if not is_valid_id(text):
		_add(path, "must be lower_snake_case (a-z, 0-9, _), got %s" % describe(value))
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
		_add(path, "must be one of %s, got %s" % [", ".join(options), describe(value)])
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
		error(field, "expected an array, got %s" % describe(data[field]))
		return []
	var items: Array = data[field]
	if required and items.is_empty():
		error(field, "must not be empty")
	return items


func _append_unique(out: Array[StringName], value: StringName, field: String) -> void:
	if value.is_empty():
		return
	if out.has(value):
		error(field, "%s is listed twice" % describe(String(value)))
		return
	out.append(value)


func _add(path: String, message: String) -> void:
	_errors.append(ContentError.new(file, entry, path, message))
