class_name Scenario
extends RefCounted
## A reproducible game situation: a seed plus a command log (TECH §10). Read
## from [code]scenarios/<name>.json[/code] by [ScenarioLoader], built into a
## world by [ScenarioRun]. Scenarios start from [method NewGame.create_world],
## so they stay valid when the save format changes.
## [codeblock]
## {
##   "description": "Golden-hour showcase of the farmyard.",
##   "seed": 20261206,
##   "time": "17:30",
##   "commands": [
##     {"type": "place_structure", "args": {"map": "farm", "def": "sea_intake", "x": 35, "y": 117, "rotation": 0}}
##   ],
##   "advance_minutes": 30,
##   "camera_presets": {"default": {"focus": [55, 122], "yaw_step": 0, "size": 22}},
##   "default_camera": "default"
## }
## [/codeblock]
## - [code]seed[/code] (required): the world seed, a whole number (or a decimal
##   string for values above 2^53).
## - [code]time[/code]: "HH:MM", the time of day on day 1 the scenario starts at
##   (the clock jumps there before the commands run). Default: the new-game
##   start, 06:00.
## - [code]commands[/code]: command log entries in [method SimCommand.to_dict]
##   form. Every command carries its map id in its args (D4). They are all
##   pushed before the first tick, so they apply in order on tick 0.
## - [code]advance_minutes[/code]: game minutes simulated after that tick.
## - [code]camera_presets[/code]: named [ScenarioCamera]s; [code]default_camera[/code]
##   names the one used when [code]--camera[/code] isn't given.
## - Keys starting with "_" are comments.

## Scenario name (the file name without [code].json[/code]).
var name: String = ""
## One line for people reading the file or a report.
var description: String = ""
## The world seed.
var world_seed: int = 0
## Start time of day as (hour, minute), or (-1, -1) for the new-game start.
var start_time: Vector2i = Vector2i(-1, -1)
## The command log, as validated [method SimCommand.to_dict] entries. Use
## [method make_commands] for fresh command objects.
var commands: Array[Dictionary] = []
## Game minutes simulated after the commands' tick.
var advance_minutes: float = 0.0
## Camera presets by name.
var camera_presets: Dictionary[StringName, ScenarioCamera] = {}
## Name of the preset used by default, or empty for the view's own start view.
var default_camera: StringName = &""
## Problems found while loading, one line each ("<file>: <where>: <message>").
## A scenario with errors must not be run.
var errors: PackedStringArray = PackedStringArray()


## True when the file loaded without problems.
func is_valid() -> bool:
	return errors.is_empty()


## True when [member start_time] is set.
func has_start_time() -> bool:
	return start_time.x >= 0


## Fresh command objects for one run, in log order. Commands are single-use
## (they keep results such as [member PlaceStructureCommand.placed_id]), so
## every run makes its own.
func make_commands(registry: CommandRegistry = null) -> Array[SimCommand]:
	var reg: CommandRegistry = registry if registry != null else CommandRegistry.shared()
	var out: Array[SimCommand] = []
	for entry: Dictionary in commands:
		var command: SimCommand = reg.from_dict(entry)
		if command != null:
			out.append(command)
	return out


## The preset called [param preset_name], or null.
func camera(preset_name: StringName) -> ScenarioCamera:
	return camera_presets.get(preset_name, null)


## Preset names, sorted.
func camera_names() -> PackedStringArray:
	var names: PackedStringArray = PackedStringArray()
	for key: StringName in camera_presets:
		names.append(String(key))
	names.sort()
	return names


## Game ticks simulated after the commands' tick ([member advance_minutes]).
func advance_ticks() -> int:
	return GameClock.ticks_from_minutes(advance_minutes)


## The scenario in file form, for a future ScenarioRecorder (TECH §10).
func to_dict() -> Dictionary:
	var out: Dictionary = {}
	if not description.is_empty():
		out["description"] = description
	if absi(world_seed) < (1 << 53):
		out["seed"] = world_seed
	else:
		out["seed"] = str(world_seed)
	if has_start_time():
		out["time"] = format_time(start_time)
	out["commands"] = commands.duplicate(true)
	out["advance_minutes"] = advance_minutes
	if not camera_presets.is_empty():
		var presets: Dictionary = {}
		for preset_name: String in camera_names():
			presets[preset_name] = camera_presets[StringName(preset_name)].to_dict()
		out["camera_presets"] = presets
	if not default_camera.is_empty():
		out["default_camera"] = String(default_camera)
	return out


## Parses "HH:MM" (00:00 to 23:59) into (hour, minute); (-1, -1) when it
## doesn't parse.
static func parse_time(text: String) -> Vector2i:
	var parts: PackedStringArray = text.strip_edges().split(":")
	if parts.size() != 2 or parts[0].length() < 1 or parts[0].length() > 2 or parts[1].length() != 2:
		return Vector2i(-1, -1)
	if not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return Vector2i(-1, -1)
	var h: int = parts[0].to_int()
	var m: int = parts[1].to_int()
	if h < 0 or h >= GameClock.HOURS_PER_DAY or m < 0 or m >= 60:
		return Vector2i(-1, -1)
	return Vector2i(h, m)


## (hour, minute) as "HH:MM".
static func format_time(hm: Vector2i) -> String:
	return "%02d:%02d" % [hm.x, hm.y]
