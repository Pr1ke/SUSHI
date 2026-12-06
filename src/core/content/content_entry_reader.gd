class_name ContentEntryReader
extends ContentValueChecks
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


## A reader for the top-level entry at [param index] (0-based) of [param p_file].
## Reads and checks its [code]id[/code] (required, lower_snake_case).
static func for_entry(p_file: String, index: int, p_data: Dictionary, p_errors: Array[ContentError],
		p_refs: Array[ContentRef]) -> ContentEntryReader:
	var r: ContentEntryReader = ContentEntryReader.new(p_file, "entry #%d" % (index + 1), p_data, p_errors, p_refs)
	var raw: String = r.req_string("id")
	if raw.is_empty():
		return r
	if not ContentText.is_valid_id(raw):
		r.error("id", "must be lower_snake_case (a-z, 0-9, _), got %s" % ContentText.describe(raw))
		return r
	r.id = StringName(raw)
	r.entry = raw
	return r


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
	return _name_list(field, required, allowed, &"")


## An optional list of free-form tags (lower_snake_case strings, no repeats).
func tag_list(field: String) -> Array[StringName]:
	return _name_list(field, false, [], &"")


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
	return _name_list(field, required, [], table)


## An object whose keys are ids in [param table] and whose values are whole
## numbers in [param min_value]..[param max_value].
func ref_int_map(field: String, table: StringName, min_value: int, max_value: int) -> Dictionary[StringName, int]:
	var out: Dictionary[StringName, int] = {}
	if not has(field):
		return out
	if not (data[field] is Dictionary):
		error(field, "expected an object, got %s" % ContentText.describe(data[field]))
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

## An optional [code][width, height][/code] footprint in tiles (each 1 to
## [param max_side]); [param fallback] when absent.
func opt_size(field: String, fallback: Vector2i, max_side: int = 64) -> Vector2i:
	if not has(field):
		return fallback
	var items: Array = DataRead.as_array(data[field])
	if not (data[field] is Array) or items.size() != 2:
		error(field, "expected [width, height], got %s" % ContentText.describe(data[field]))
		return fallback
	var w: int = int(_number("%s[0]" % _path(field), items[0], 1.0, 1.0, max_side, false, true))
	var h: int = int(_number("%s[1]" % _path(field), items[1], 1.0, 1.0, max_side, false, true))
	return Vector2i(w, h)


## A list of exactly [param count] whole numbers in [param min_value]..[param max_value]
## (a position [code][x, y][/code], a rectangle [code][x, y, w, h][/code]). Empty
## when absent (an error too when [param required]) or malformed.
func int_list(field: String, count: int, required: bool, min_value: int = 0, max_value: int = 65535) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	if not has(field):
		if required:
			error(field, "missing required field")
		return out
	var items: Array = DataRead.as_array(data[field])
	if not (data[field] is Array) or items.size() != count:
		error(field, "expected a list of %d numbers, got %s" % [count, ContentText.describe(data[field])])
		return out
	for i: int in count:
		var before: int = _errors.size()
		var value: float = _number("%s[%d]" % [_path(field), i], items[i], 0.0, min_value, max_value, false, true)
		if _errors.size() != before:
			return PackedInt32Array()
		out.append(int(value))
	return out


## A list of non-empty strings, kept as written. Required lists must have at
## least one string.
func string_list(field: String, required: bool) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var items: Array = _list_items(field, required)
	for i: int in items.size():
		if typeof(items[i]) != TYPE_STRING or str(items[i]).is_empty():
			_add("%s[%d]" % [_path(field), i], "expected a non-empty string, got %s" % ContentText.describe(items[i]))
			continue
		out.append(str(items[i]))
	return out


## A required time of day [code]"HH:MM"[/code] (00:00 to 24:00) in minutes after
## midnight, or -1 when it is missing or invalid.
func req_time_of_day(field: String) -> int:
	if not _require(field):
		return -1
	var minutes: int = ContentText.parse_time_of_day(data[field])
	if minutes < 0:
		error(field, "expected a time \"HH:MM\" between 00:00 and 24:00, got %s" % ContentText.describe(data[field]))
	return minutes


## A nested object as a reader (field paths prefixed with [param field]), or
## null when it is absent (an error too when [param required]) or not an object.
func object(field: String, required: bool) -> ContentEntryReader:
	if not has(field):
		if required:
			error(field, "missing required field")
		return null
	if not (data[field] is Dictionary):
		error(field, "expected an object, got %s" % ContentText.describe(data[field]))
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
			_errors.append(ContentError.new(file, entry, path, "expected an object, got %s" % ContentText.describe(items[i])))
			continue
		var nested: Dictionary = items[i]
		out.append(ContentEntryReader.new(file, entry, nested, _errors, _refs, path + "."))
	return out
