extends GutTest
## Smoke test for the M0-01 tooling. Proves GUT runs headless, and guards the
## locked project settings (TECH §1) so an accidental editor change shows up as a
## failing test.

const PINNED_VERSION_KEY: String = "project_sushi/engine/godot_version"
const WARNINGS: String = "debug/gdscript/warnings/"

## GDScript warning levels as stored in project.godot.
enum WarnLevel { IGNORE = 0, WARN = 1, ERROR = 2 }


func test_project_name() -> void:
	assert_eq(ProjectSettings.get_setting("application/config/name"), "Reel to Roll")


func test_main_scene_loads() -> void:
	var path: String = str(ProjectSettings.get_setting("application/run/main_scene"))
	assert_eq(path, "res://src/app/main.tscn")
	assert_true(load(path) is PackedScene, "main scene should load as a PackedScene")


func test_window_defaults() -> void:
	assert_eq(ProjectSettings.get_setting("display/window/size/viewport_width"), 1600)
	assert_eq(ProjectSettings.get_setting("display/window/size/viewport_height"), 900)
	assert_eq(ProjectSettings.get_setting("display/window/size/resizable"), true)


func test_renderer_is_forward_plus() -> void:
	assert_eq(ProjectSettings.get_setting("rendering/renderer/rendering_method"), "forward_plus")


func test_untyped_declaration_is_an_error() -> void:
	assert_eq(ProjectSettings.get_setting(WARNINGS + "untyped_declaration"), WarnLevel.ERROR)


func test_unsafe_warnings_are_warnings() -> void:
	for key: String in ["unsafe_property_access", "unsafe_method_access", "unsafe_cast",
			"unsafe_call_argument", "unsafe_void_return"]:
		assert_eq(ProjectSettings.get_setting(WARNINGS + key), WarnLevel.WARN, key)


func test_return_value_discarded_is_off() -> void:
	assert_eq(ProjectSettings.get_setting(WARNINGS + "return_value_discarded"), WarnLevel.IGNORE)


func test_running_engine_matches_pinned_version() -> void:
	var info: Dictionary = Engine.get_version_info()
	var running: String = "%d.%d.%d.%s" % [info["major"], info["minor"], info["patch"], info["status"]]
	assert_eq(running, ProjectSettings.get_setting(PINNED_VERSION_KEY),
			"run tests with the Godot build pinned in project.godot (see TECH §1)")
