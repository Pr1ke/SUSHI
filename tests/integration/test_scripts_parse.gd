extends GutTest
## Loads every GDScript file under res://src and res://tests. A script that fails
## to parse (an untyped declaration is a parse error in this project, TECH §1)
## then fails the run even when no other test loads it.

## Folders whose scripts must all parse.
const ROOTS: Array[String] = ["res://src", "res://tests"]
## Folders skipped on purpose (fixtures may hold deliberately broken files).
const SKIP: Array[String] = ["res://tests/fixtures"]


func test_all_project_scripts_parse() -> void:
	var paths: Array[String] = []
	for root: String in ROOTS:
		_collect_scripts(root, paths)
	assert_gt(paths.size(), 0, "expected to find project scripts")
	for path: String in paths:
		var script: Script = load(path) as Script
		# A script that already failed to load stays cached as an invalid Script,
		# so load() alone can return non-null. Invalid scripts can't instantiate.
		var ok: bool = script != null and (script.can_instantiate() or script.is_abstract())
		assert_true(ok, "script failed to parse: " + path)


func _collect_scripts(dir_path: String, out: Array[String]) -> void:
	if SKIP.has(dir_path):
		return
	for file: String in DirAccess.get_files_at(dir_path):
		if file.get_extension() == "gd":
			out.append(dir_path.path_join(file))
	for sub: String in DirAccess.get_directories_at(dir_path):
		_collect_scripts(dir_path.path_join(sub), out)
