extends SceneTree
## Warnings lint, game side (TECH §10, [code]tools/lint.ps1[/code]). Run headless as
## the main loop: [code]godot --headless -s res://src/debug/lint/lint_runner.gd -- <mode>[/code].
##
## - [code]--lint-list-warnings=<file>[/code]: writes an [code]override.cfg[/code]
##   body to [code]<file>[/code] that raises every GDScript warning to an error,
##   except the ones the project turns off on purpose ([constant KEEP_OFF]), then quits.
## - [code]--lint-load[/code]: loads every [code].gd[/code] file under
##   [constant ROOTS] (skipping [constant SKIP]) and prints one
##   [code][lint] FAIL <path>[/code] line per script that doesn't compile, then
##   [code][lint] checked N, failed M[/code]. Exit code 0 when every script compiles.
## With the override in place, a warning is a compile error, so the engine prints
## it as [code]SCRIPT ERROR: Parse Error: ...[/code] with the file and line;
## [code]lint.ps1[/code] collects those lines from the log.
## No [code]class_name[/code]: it is a main-loop script, never referenced.

## Folders whose scripts are linted.
const ROOTS: Array[String] = ["res://src", "res://tests"]
## Folders skipped on purpose (fixtures may hold deliberately broken files).
const SKIP: Array[String] = ["res://tests/fixtures"]
## Warnings the project turns off on purpose (project.godot); they stay off.
const KEEP_OFF: Array[String] = ["return_value_discarded"]
## Prefix of the GDScript warning settings.
const WARNING_PREFIX: String = "debug/gdscript/warnings/"
## Warning settings that are switches, not levels.
const NOT_LEVELS: Array[String] = ["enable", "exclude_addons", "renamed_in_godot_4_hint", "directory_rules"]


func _initialize() -> void:
	var code: int = 0
	var list_target: String = UserArgs.get_value("lint-list-warnings")
	if not list_target.is_empty():
		code = _write_override(list_target)
	elif UserArgs.has_flag("lint-load"):
		code = _load_all()
	else:
		push_error("[lint] expected --lint-list-warnings=<file> or --lint-load")
		code = 2
	quit(code)


## The [code]override.cfg[/code] text that raises every warning level setting
## to 2 (error), except [constant KEEP_OFF].
static func override_text() -> String:
	var lines: PackedStringArray = PackedStringArray(["[debug]", ""])
	lines.append("gdscript/warnings/enable=true")
	for key: String in warning_keys():
		var level: int = 0 if KEEP_OFF.has(key) else 2
		lines.append("gdscript/warnings/%s=%d" % [key, level])
	return "\n".join(lines) + "\n"


## Names of every GDScript warning level setting the running engine has, sorted.
static func warning_keys() -> Array[String]:
	var keys: Array[String] = []
	for prop: Dictionary in ProjectSettings.get_property_list():
		var full: String = str(prop.get("name", ""))
		if not full.begins_with(WARNING_PREFIX):
			continue
		var key: String = full.substr(WARNING_PREFIX.length())
		var type: int = prop.get("type", TYPE_NIL)
		if NOT_LEVELS.has(key) or key.contains("/") or type != TYPE_INT:
			continue
		keys.append(key)
	keys.sort()
	return keys


## Every [code].gd[/code] path under [constant ROOTS], sorted, minus [constant SKIP].
static func script_paths() -> Array[String]:
	var paths: Array[String] = []
	for root_dir: String in ROOTS:
		_collect(root_dir, paths)
	paths.sort()
	return paths


func _write_override(path: String) -> int:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("[lint] can't write %s: %s" % [path, error_string(FileAccess.get_open_error())])
		return 1
	file.store_string(override_text())
	file.close()
	print("[lint] wrote %s (%d warning settings)" % [path, warning_keys().size()])
	return 0


func _load_all() -> int:
	var paths: Array[String] = script_paths()
	var failed: int = 0
	for path: String in paths:
		var script: Script = load(path) as Script
		var ok: bool = script != null and (script.can_instantiate() or script.is_abstract())
		if not ok:
			failed += 1
			print("[lint] FAIL %s" % path)
	print("[lint] checked %d, failed %d" % [paths.size(), failed])
	return 0 if failed == 0 else 1


static func _collect(dir_path: String, out: Array[String]) -> void:
	if SKIP.has(dir_path):
		return
	for file: String in DirAccess.get_files_at(dir_path):
		if file.get_extension() == "gd":
			out.append(dir_path.path_join(file))
	for sub: String in DirAccess.get_directories_at(dir_path):
		_collect(dir_path.path_join(sub), out)
