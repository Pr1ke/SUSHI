class_name ScriptCatalog
extends RefCounted
## Finds script classes by base class, so systems and commands register
## themselves just by existing (no central list for parallel tasks to fight over).
##
## Reads Godot's global class list ([code]class_name[/code] scripts), which the
## editor and the tools' import pass keep up to date. Only scripts under a given
## folder are returned, so test-only classes under [code]res://tests/[/code] never
## leak into the game. Abstract classes ([code]@abstract[/code]) are skipped.


## Non-abstract script classes under [param path_prefix] that extend
## [param base_class] (directly or indirectly), sorted by class name.
static func subclasses_of(base_class: StringName, path_prefix: String) -> Array[GDScript]:
	var base_of: Dictionary[String, String] = {}
	var entries: Array[Dictionary] = []
	for entry: Dictionary in ProjectSettings.get_global_class_list():
		base_of[str(entry.get("class", ""))] = str(entry.get("base", ""))
		entries.append(entry)
	var wanted: String = String(base_class)
	var matches: Dictionary[String, String] = {}   # class name → path
	for entry: Dictionary in entries:
		var name: String = str(entry.get("class", ""))
		var path: String = str(entry.get("path", ""))
		var is_abstract: bool = entry.get("is_abstract", false)
		if is_abstract or not path.begins_with(path_prefix):
			continue
		if _extends(name, wanted, base_of):
			matches[name] = path
	var names: Array[String] = []
	for name: String in matches:
		names.append(name)
	names.sort()
	var scripts: Array[GDScript] = []
	for name: String in names:
		var script: GDScript = load(matches[name]) as GDScript
		if script == null:
			push_error("ScriptCatalog: could not load %s (%s)" % [name, matches[name]])
			continue
		scripts.append(script)
	return scripts


static func _extends(name: String, wanted: String, base_of: Dictionary[String, String]) -> bool:
	var current: String = base_of.get(name, "")
	var guard: int = 0
	while not current.is_empty() and guard < 64:
		if current == wanted:
			return true
		current = base_of.get(current, "")
		guard += 1
	return false
