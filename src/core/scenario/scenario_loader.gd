class_name ScenarioLoader
extends RefCounted
## Reads [code]scenarios/<name>.json[/code] into a [Scenario] (format: see
## [Scenario]). Never stops at the first problem: every problem becomes one
## line in [member Scenario.errors], naming the file and the field.
## [codeblock]
## var s: Scenario = ScenarioLoader.load_named("style_frame")
## if not s.is_valid():
##     for line: String in s.errors: printerr(line)
## [/codeblock]
## Checks: JSON syntax, unknown keys (typos), the seed, "HH:MM" times, each
## command's type and argument names (against [CommandRegistry]), a
## non-negative [code]advance_minutes[/code], and the camera presets. Whether a
## command is [i]allowed[/i] (terrain, coins...) is only known when it runs:
## [ScenarioRun] reports rejected commands.

## Folder holding the scenario files.
const DIR: String = "res://scenarios"
## Top-level keys a scenario may have (keys starting with "_" are comments).
const KEYS: PackedStringArray = ["description", "seed", "time", "commands", "advance_minutes",
		"camera_presets", "default_camera"]
## Keys a command entry may have.
const COMMAND_KEYS: PackedStringArray = ["type", "args"]


## The path of scenario [param scenario_name] in [param dir].
static func path_for(scenario_name: String, dir: String = DIR) -> String:
	return dir.path_join(scenario_name + ".json")


## Loads scenario [param name_or_path]: a bare name ([code]"empty"[/code]) is
## looked up in [param dir]; anything ending in [code].json[/code] is used as a
## path.
static func load_named(name_or_path: String, dir: String = DIR) -> Scenario:
	var path: String = name_or_path if name_or_path.ends_with(".json") else path_for(name_or_path, dir)
	return load_file(path)


## Loads the scenario file at [param path].
static func load_file(path: String) -> Scenario:
	if not FileAccess.file_exists(path):
		var missing: Scenario = Scenario.new()
		missing.name = path.get_file().get_basename()
		missing.errors.append("%s: scenario file not found (%s)" % [path.get_file(), path])
		return missing
	return parse(FileAccess.get_file_as_string(path), path.get_file())


## Parses scenario JSON [param text]. [param file_name] names it in messages and
## gives the scenario its name.
static func parse(text: String, file_name: String) -> Scenario:
	var s: Scenario = Scenario.new()
	s.name = file_name.get_basename()
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		# get_error_line() is 0-based in 4.7.
		s.errors.append("%s: line %d: invalid JSON: %s" % [file_name, json.get_error_line() + 1, json.get_error_message()])
		return s
	var root: Variant = json.data
	if not root is Dictionary:
		s.errors.append("%s: expected a JSON object at the top level" % file_name)
		return s
	var data: Dictionary = root
	var errors: PackedStringArray = PackedStringArray()
	for key: Variant in data:
		var k: String = str(key)
		if not k.begins_with("_") and not KEYS.has(k):
			errors.append("unknown key \"%s\" (expected %s)" % [k, ", ".join(KEYS)])
	_read_header(s, data, errors)
	_read_commands(s, data, errors)
	_read_cameras(s, data, errors)
	for line: String in errors:
		s.errors.append("%s: %s" % [file_name, line])
	return s


## True for a JSON number.
static func is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT


static func _read_header(s: Scenario, data: Dictionary, errors: PackedStringArray) -> void:
	if data.has("description"):
		if typeof(data["description"]) != TYPE_STRING:
			errors.append("description: expected a string")
		else:
			s.description = DataRead.as_string(data["description"])
	if not data.has("seed"):
		errors.append("seed: missing; every scenario needs a world seed (a whole number)")
	else:
		var seed_value: Variant = data["seed"]
		var ok: bool = false
		if typeof(seed_value) == TYPE_FLOAT:
			var f: float = seed_value
			ok = is_equal_approx(f, roundf(f)) and absf(f) < 9.0e15
		elif typeof(seed_value) == TYPE_STRING:
			ok = str(seed_value).is_valid_int()
		elif typeof(seed_value) == TYPE_INT:
			ok = true
		if ok:
			s.world_seed = DataRead.as_int(seed_value)
		else:
			errors.append("seed: expected a whole number (or a decimal string), got %s" % JSON.stringify(seed_value))
	if data.has("time"):
		var hm: Vector2i = Scenario.parse_time(DataRead.as_string(data["time"]))
		if hm.x < 0:
			errors.append("time: expected \"HH:MM\" between 00:00 and 23:59, got %s" % JSON.stringify(data["time"]))
		else:
			s.start_time = hm
	if data.has("advance_minutes"):
		var minutes: Variant = data["advance_minutes"]
		if not is_number(minutes) or DataRead.as_float(minutes) < 0.0:
			errors.append("advance_minutes: expected a number of game minutes >= 0, got %s" % JSON.stringify(minutes))
		else:
			s.advance_minutes = DataRead.as_float(minutes)


static func _read_commands(s: Scenario, data: Dictionary, errors: PackedStringArray) -> void:
	if not data.has("commands"):
		return
	if not data["commands"] is Array:
		errors.append("commands: expected a list of {\"type\", \"args\"} entries")
		return
	var registry: CommandRegistry = CommandRegistry.shared()
	var list: Array = data["commands"]
	for i: int in list.size():
		var where: String = "commands[%d]" % i
		if not list[i] is Dictionary:
			errors.append("%s: expected an object {\"type\", \"args\"}" % where)
			continue
		var entry: Dictionary = list[i]
		var type: StringName = DataRead.as_string_name(entry.get("type"))
		if type.is_empty():
			errors.append("%s: missing \"type\" (a command type such as \"place_structure\")" % where)
			continue
		if not registry.has_type(type):
			errors.append("%s: unknown command type \"%s\" (known: %s)" % [where, type, _join(registry.type_ids())])
			continue
		where = "%s (%s)" % [where, type]
		var entry_problem: String = _unknown_keys(entry, COMMAND_KEYS)
		if not entry_problem.is_empty():
			errors.append("%s: %s" % [where, entry_problem])
			continue
		if entry.has("args") and not entry["args"] is Dictionary:
			errors.append("%s: \"args\" must be an object" % where)
			continue
		var args: Dictionary = DataRead.as_dict(entry.get("args"))
		var command: SimCommand = registry.create(type)
		command.args_from_dict(args)
		var known: Dictionary = command.args_to_dict()
		var unknown: PackedStringArray = PackedStringArray()
		for key: Variant in args:
			var k: String = str(key)
			if not k.begins_with("_") and not known.has(k):
				unknown.append(k)
		if not unknown.is_empty():
			errors.append("%s: unknown argument%s %s (expected %s)" % [where, "s" if unknown.size() > 1 else "",
					", ".join(_quoted(unknown)), ", ".join(_quoted(PackedStringArray(known.keys())))])
			continue
		s.commands.append(command.to_dict())


static func _read_cameras(s: Scenario, data: Dictionary, errors: PackedStringArray) -> void:
	if data.has("camera_presets"):
		if not data["camera_presets"] is Dictionary:
			errors.append("camera_presets: expected an object of named presets")
		else:
			var presets: Dictionary = data["camera_presets"]
			for key: Variant in presets:
				var preset_name: String = str(key)
				if preset_name.begins_with("_"):
					continue
				var where: String = "camera_presets.%s" % preset_name
				if not presets[key] is Dictionary:
					errors.append("%s: expected an object {\"focus\", \"yaw_step\", \"size\"}" % where)
					continue
				var preset: Dictionary = presets[key]
				s.camera_presets[StringName(preset_name)] = ScenarioCamera.read(StringName(preset_name), preset, where, errors)
	if data.has("default_camera"):
		var default_name: StringName = DataRead.as_string_name(data["default_camera"])
		if not s.camera_presets.has(default_name):
			errors.append("default_camera: \"%s\" is not one of the camera_presets (%s)"
					% [default_name, ", ".join(s.camera_names())])
		else:
			s.default_camera = default_name


static func _unknown_keys(entry: Dictionary, allowed: PackedStringArray) -> String:
	for key: Variant in entry:
		var k: String = str(key)
		if not k.begins_with("_") and not allowed.has(k):
			return "unknown key \"%s\" (expected %s)" % [k, ", ".join(allowed)]
	return ""


static func _join(names: Array[StringName]) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for n: StringName in names:
		parts.append(String(n))
	return ", ".join(parts)


static func _quoted(names: PackedStringArray) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for n: String in names:
		out.append("\"%s\"" % n)
	return out
