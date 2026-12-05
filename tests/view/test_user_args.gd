extends GutTest
## Command-line helpers for the debug tools: UserArgs and the path handling of
## the ShotCapture autoload (src/debug/shot_capture.gd).

const ShotCaptureScript := preload("res://src/debug/shot_capture.gd")
const ARGS: PackedStringArray = ["--shot=out/screens/a.png", "--quit", "--shot-delay-frames=12",
		"--cam-focus=52,122", "--bad-int=x"]


func test_get_value_reads_name_equals_value() -> void:
	assert_eq(UserArgs.get_value("shot", "", ARGS), "out/screens/a.png")
	assert_eq(UserArgs.get_value("missing", "fallback", ARGS), "fallback")
	assert_eq(UserArgs.get_value("sho", "none", ARGS), "none", "no prefix matches")


func test_get_int_falls_back_on_bad_values() -> void:
	assert_eq(UserArgs.get_int("shot-delay-frames", 60, ARGS), 12)
	assert_eq(UserArgs.get_int("bad-int", 60, ARGS), 60)
	assert_eq(UserArgs.get_int("missing", 7, ARGS), 7)


func test_has_flag_matches_whole_names_only() -> void:
	assert_true(UserArgs.has_flag("quit", ARGS))
	assert_true(UserArgs.has_flag("shot", ARGS), "a name=value argument counts too")
	assert_false(UserArgs.has_flag("qui", ARGS))
	assert_false(UserArgs.has_flag("ghost", ARGS))


func test_parse_vector2_accepts_comma_or_space() -> void:
	assert_eq(UserArgs.parse_vector2("52,122", Vector2.ZERO), Vector2(52, 122))
	assert_eq(UserArgs.parse_vector2("52 122", Vector2.ZERO), Vector2(52, 122), "PowerShell's form")
	assert_eq(UserArgs.parse_vector2("1.5, -2", Vector2.ZERO), Vector2(1.5, -2))
	assert_eq(UserArgs.parse_vector2("1,2,3", Vector2.ONE), Vector2.ONE)
	assert_eq(UserArgs.parse_vector2("", Vector2.ONE), Vector2.ONE)
	assert_eq(UserArgs.parse_vector2("a,b", Vector2.ONE), Vector2.ONE)


func test_shot_paths_resolve_against_the_project_folder() -> void:
	var root: String = ProjectSettings.globalize_path("res://")
	var rel: String = ShotCaptureScript.resolve_path("out/screens/a.png")
	assert_true(rel.is_absolute_path(), rel)
	assert_eq(rel, root.path_join("out/screens/a.png").simplify_path())
	assert_eq(ShotCaptureScript.resolve_path("res://out/b.png"), root.path_join("out/b.png"))
	assert_eq(ShotCaptureScript.resolve_path("C:/tmp/c.png"), "C:/tmp/c.png")
