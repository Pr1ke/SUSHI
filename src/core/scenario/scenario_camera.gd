class_name ScenarioCamera
extends RefCounted
## One named camera preset of a [Scenario] (TECH §10): where the isometric
## camera looks, its rotation step and its zoom. Plain data; the view applies it
## ([code]IsoCamera.snap_to[/code]).
## [codeblock]
## "camera_presets": {
##   "default": {"focus": [55, 122], "yaw_step": 0, "size": 22},
##   "tank":    {"map": "farm", "focus": [43.5, 117.5], "size": 10}
## }
## [/codeblock]
## [member focus] is a ground point in tiles (world X, Z; tile [code](x, y)[/code]
## covers [code]x..x+1[/code]). The zoom limits mirror ART §2 / [code]IsoCamera[/code].

## Smallest orthographic size (ART §2: close-up of a tank).
const MIN_SIZE: float = 8.0
## Largest orthographic size (ART §2: district view).
const MAX_SIZE: float = 60.0
## Zoom used when a preset gives none (ART §2 default).
const DEFAULT_SIZE: float = 22.0
## Keys a preset may have (keys starting with "_" are comments).
const KEYS: PackedStringArray = ["map", "focus", "yaw_step", "size"]

## Preset name ([code]&"default"[/code], [code]&"tank"[/code]...).
var name: StringName = &""
## Map the camera shows. Only the farm can be shown until map switching (M1-09).
var map_id: StringName = &"farm"
## Ground point looked at, in tiles (world X, Z).
var focus: Vector2 = Vector2.ZERO
## Rotation step, 0 to 3 (quarter turns, see [code]IsoMath[/code]).
var yaw_step: int = 0
## Orthographic size, [constant MIN_SIZE] to [constant MAX_SIZE].
var size: float = DEFAULT_SIZE


## The preset as JSON-safe data (the scenario file form).
func to_dict() -> Dictionary:
	return {"map": String(map_id), "focus": [focus.x, focus.y], "yaw_step": yaw_step, "size": size}


## Reads a preset named [param p_name] from [param data]. Problems are appended
## to [param errors] as "<where>: <message>" lines, prefixed with [param where];
## the preset is still returned with defaults for the bad fields.
static func read(p_name: StringName, data: Dictionary, where: String, errors: PackedStringArray) -> ScenarioCamera:
	var cam: ScenarioCamera = ScenarioCamera.new()
	cam.name = p_name
	for key: Variant in data:
		var k: String = str(key)
		if not k.begins_with("_") and not KEYS.has(k):
			errors.append("%s: unknown key \"%s\" (expected %s)" % [where, k, ", ".join(KEYS)])
	if data.has("map"):
		var map_text: String = DataRead.as_string(data["map"])
		if map_text.is_empty():
			errors.append("%s.map: expected a map id such as \"farm\"" % where)
		else:
			cam.map_id = StringName(map_text)
	var focus_list: Array = DataRead.as_array(data.get("focus"))
	if not data.has("focus"):
		errors.append("%s.focus: missing; expected [x, z] in tiles" % where)
	elif focus_list.size() != 2 or not ScenarioLoader.is_number(focus_list[0]) or not ScenarioLoader.is_number(focus_list[1]):
		errors.append("%s.focus: expected [x, z] (two numbers), got %s" % [where, JSON.stringify(data["focus"])])
	else:
		cam.focus = Vector2(DataRead.as_float(focus_list[0]), DataRead.as_float(focus_list[1]))
	if data.has("yaw_step"):
		var step: Variant = data["yaw_step"]
		var step_value: int = DataRead.as_int(step, -1)
		if not _is_whole(step) or step_value < 0 or step_value > 3:
			errors.append("%s.yaw_step: expected a whole number 0 to 3, got %s" % [where, JSON.stringify(step)])
		else:
			cam.yaw_step = step_value
	if data.has("size"):
		var zoom: Variant = data["size"]
		var zoom_value: float = DataRead.as_float(zoom, -1.0)
		if not ScenarioLoader.is_number(zoom) or zoom_value < MIN_SIZE or zoom_value > MAX_SIZE:
			errors.append("%s.size: expected a number %d to %d, got %s"
					% [where, int(MIN_SIZE), int(MAX_SIZE), JSON.stringify(zoom)])
		else:
			cam.size = zoom_value
	return cam


static func _is_whole(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) == TYPE_FLOAT:
		var f: float = value
		return is_equal_approx(f, roundf(f))
	return false
