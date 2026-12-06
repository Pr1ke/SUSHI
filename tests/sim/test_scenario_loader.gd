extends GutTest
## M0-08: ScenarioLoader reads a valid scenario, and every kind of mistake in a
## scenario file gives exactly one clear line naming the file and the field.

const VALID: String = """{
  "_note": "comment keys are ignored",
  "description": "Test scenario",
  "seed": 42,
  "time": "17:30",
  "commands": [
    {"type": "place_structure", "args": {"map": "farm", "def": "pipe", "x": 50, "y": 120, "rotation": 0}},
    {"type": "paint_area", "args": {"map": "farm", "def": "paddy_plot", "x": 60, "y": 120, "w": 2, "h": 2}, "_note": "ok"}
  ],
  "advance_minutes": 30,
  "camera_presets": {
    "default": {"focus": [55, 122]},
    "close": {"map": "farm", "focus": [43.5, 117.5], "yaw_step": 3, "size": 10}
  },
  "default_camera": "close"
}"""


func test_a_valid_scenario_loads_every_field() -> void:
	var s: Scenario = ScenarioLoader.parse(VALID, "valid.json")
	assert_eq(s.errors, PackedStringArray(), "no errors")
	assert_true(s.is_valid())
	assert_eq(s.name, "valid")
	assert_eq(s.description, "Test scenario")
	assert_eq(s.world_seed, 42)
	assert_eq(s.start_time, Vector2i(17, 30))
	assert_eq(s.advance_minutes, 30.0)
	assert_eq(s.advance_ticks(), 250, "30 game minutes = 250 ticks")
	assert_eq(s.commands.size(), 2)
	var commands: Array[SimCommand] = s.make_commands()
	assert_eq(commands.size(), 2)
	var place: PlaceStructureCommand = commands[0] as PlaceStructureCommand
	assert_not_null(place, "a PlaceStructureCommand")
	assert_eq(place.map_id, &"farm", "commands carry their map id (D4)")
	assert_eq(place.def_id, &"pipe")
	assert_eq(place.origin, Vector2i(50, 120))
	var paint: PaintAreaCommand = commands[1] as PaintAreaCommand
	assert_not_null(paint)
	assert_eq(paint.rect, Rect2i(60, 120, 2, 2))
	assert_ne(s.make_commands()[0], commands[0], "every run gets fresh command objects")
	assert_eq(s.camera_names(), PackedStringArray(["close", "default"]))
	assert_eq(s.default_camera, &"close")
	var close: ScenarioCamera = s.camera(&"close")
	assert_eq(close.map_id, &"farm")
	assert_eq(close.focus, Vector2(43.5, 117.5))
	assert_eq(close.yaw_step, 3)
	assert_eq(close.size, 10.0)
	var plain: ScenarioCamera = s.camera(&"default")
	assert_eq(plain.yaw_step, 0, "default rotation")
	assert_eq(plain.size, ScenarioCamera.DEFAULT_SIZE, "default zoom")


func test_a_minimal_scenario_needs_only_a_seed() -> void:
	var s: Scenario = ScenarioLoader.parse("{\"seed\": 7}", "min.json")
	assert_true(s.is_valid(), "\n".join(s.errors))
	assert_eq(s.world_seed, 7)
	assert_false(s.has_start_time())
	assert_eq(s.commands.size(), 0)
	assert_eq(s.advance_ticks(), 0)
	assert_eq(s.default_camera, &"")


func test_a_64_bit_seed_as_a_decimal_string() -> void:
	var s: Scenario = ScenarioLoader.parse("{\"seed\": \"9007199254740993\"}", "big.json")
	assert_true(s.is_valid(), "\n".join(s.errors))
	assert_eq(s.world_seed, 9007199254740993)


func test_the_shipped_scenarios_load() -> void:
	for scenario_name: String in ["empty", "style_frame"]:
		var s: Scenario = ScenarioLoader.load_named(scenario_name)
		assert_eq(s.errors, PackedStringArray(), scenario_name)
		assert_eq(s.name, scenario_name)
		assert_ne(s.default_camera, &"", "%s has a default camera" % scenario_name)


func test_to_dict_reads_back_the_same() -> void:
	var s: Scenario = ScenarioLoader.parse(VALID, "valid.json")
	var again: Scenario = ScenarioLoader.parse(JSON.stringify(s.to_dict()), "valid.json")
	assert_eq(again.errors, PackedStringArray())
	assert_eq(Canonical.to_text(again.to_dict()), Canonical.to_text(s.to_dict()))


func test_a_missing_file() -> void:
	var s: Scenario = ScenarioLoader.load_named("no_such_scenario")
	_assert_one_error(s, ["no_such_scenario.json", "not found"])


## [scenario text, words the one error line must contain].
const BROKEN: Array[Array] = [
	["{\"seed\": 1,", ["bad.json", "line", "invalid JSON"]],
	["[1, 2]", ["bad.json", "JSON object"]],
	["{\"seed\": 1, \"comands\": []}", ["unknown key \"comands\""]],
	["{\"commands\": []}", ["seed", "missing"]],
	["{\"seed\": 1.5}", ["seed", "whole number", "1.5"]],
	["{\"seed\": \"abc\"}", ["seed", "whole number"]],
	["{\"seed\": 1, \"time\": \"25:00\"}", ["time", "HH:MM", "25:00"]],
	["{\"seed\": 1, \"time\": \"7.30\"}", ["time", "HH:MM"]],
	["{\"seed\": 1, \"advance_minutes\": -5}", ["advance_minutes", ">= 0"]],
	["{\"seed\": 1, \"advance_minutes\": \"10\"}", ["advance_minutes", "number"]],
	["{\"seed\": 1, \"commands\": {}}", ["commands", "list"]],
	["{\"seed\": 1, \"commands\": [3]}", ["commands[0]", "object"]],
	["{\"seed\": 1, \"commands\": [{\"args\": {}}]}", ["commands[0]", "missing \"type\""]],
	["{\"seed\": 1, \"commands\": [{\"type\": \"plcae_structure\"}]}",
			["commands[0]", "unknown command type \"plcae_structure\"", "place_structure"]],
	["{\"seed\": 1, \"commands\": [{\"type\": \"place_structure\", \"arg\": {}}]}",
			["commands[0] (place_structure)", "unknown key \"arg\""]],
	["{\"seed\": 1, \"commands\": [{\"type\": \"place_structure\", \"args\": []}]}",
			["commands[0] (place_structure)", "\"args\" must be an object"]],
	["{\"seed\": 1, \"commands\": [{\"type\": \"place_structure\", \"args\": {\"map\": \"farm\", \"def\": \"pipe\", \"rot\": 1}}]}",
			["commands[0] (place_structure)", "unknown argument \"rot\"", "\"rotation\""]],
	["{\"seed\": 1, \"camera_presets\": []}", ["camera_presets", "object"]],
	["{\"seed\": 1, \"camera_presets\": {\"a\": 3}}", ["camera_presets.a", "object"]],
	["{\"seed\": 1, \"camera_presets\": {\"a\": {\"size\": 20}}}", ["camera_presets.a.focus", "missing"]],
	["{\"seed\": 1, \"camera_presets\": {\"a\": {\"focus\": [1]}}}", ["camera_presets.a.focus", "two numbers"]],
	["{\"seed\": 1, \"camera_presets\": {\"a\": {\"focus\": [1, 2], \"yaw_step\": 4}}}", ["camera_presets.a.yaw_step", "0 to 3"]],
	["{\"seed\": 1, \"camera_presets\": {\"a\": {\"focus\": [1, 2], \"size\": 100}}}", ["camera_presets.a.size", "8 to 60"]],
	["{\"seed\": 1, \"camera_presets\": {\"a\": {\"focus\": [1, 2], \"zoom\": 10}}}", ["camera_presets.a", "unknown key \"zoom\""]],
	["{\"seed\": 1, \"camera_presets\": {\"a\": {\"focus\": [1, 2]}}, \"default_camera\": \"b\"}",
			["default_camera", "\"b\"", "a"]],
]


func test_each_kind_of_error_gives_one_clear_line() -> void:
	for case: Array in BROKEN:
		var text: String = case[0]
		var words: Array = case[1]
		var s: Scenario = ScenarioLoader.parse(text, "bad.json")
		_assert_one_error(s, words, text)


func test_errors_are_all_collected() -> void:
	var s: Scenario = ScenarioLoader.parse(
			"{\"seed\": 1.5, \"time\": \"x\", \"commands\": [{\"type\": \"nope\"}], \"extra\": 1}", "many.json")
	assert_eq(s.errors.size(), 4, "\n".join(s.errors))


func test_parse_time() -> void:
	assert_eq(Scenario.parse_time("06:00"), Vector2i(6, 0))
	assert_eq(Scenario.parse_time("7:05"), Vector2i(7, 5))
	assert_eq(Scenario.parse_time("23:59"), Vector2i(23, 59))
	for bad: String in ["24:00", "12:60", "12", "12:5", "ab:cd", "", "-1:00"]:
		assert_eq(Scenario.parse_time(bad), Vector2i(-1, -1), bad)
	assert_eq(Scenario.format_time(Vector2i(7, 5)), "07:05")


func _assert_one_error(s: Scenario, words: Array, label: String = "") -> void:
	assert_false(s.is_valid(), "invalid: " + label)
	assert_eq(s.errors.size(), 1, "exactly one error for %s:\n%s" % [label, "\n".join(s.errors)])
	if s.errors.is_empty():
		return
	var line: String = s.errors[0]
	for word: Variant in words:
		var text: String = str(word)
		assert_string_contains(line, text)
