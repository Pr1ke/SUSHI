extends GutTest
## Enforces CLAUDE.md / TECH §2: code under src/core/ and src/sim/ never touches
## Nodes, the scene tree, Time, OS, Input, engine servers, the global RNG or
## signals. Comments and string literals are stripped before matching, so docs
## may mention these words freely.

## Folders whose scripts must stay pure.
const ROOTS: Array[String] = ["res://src/core", "res://src/sim"]

## [label, regex]. Matched against code with comments and strings blanked out.
const BANNED: Array[Array] = [
	["Node classes", "\\b(Node|Node2D|Node3D|SceneTree)\\b"],
	["scene tree access", "\\bget_tree\\s*\\("],
	["get_node shorthand ($)", "\\$[A-Za-z_\"']"],
	["Time singleton (wall clock)", "\\bTime\\s*\\."],
	["OS singleton", "\\bOS\\s*\\."],
	["Engine singleton", "\\bEngine\\s*\\."],
	["Performance singleton", "\\bPerformance\\s*\\."],
	["Input", "\\bInput(Map|Event\\w*)?\\b"],
	["engine servers", "\\b(DisplayServer|RenderingServer|AudioServer|PhysicsServer[23]D)\\b"],
	["global RNG (use world.rng(&\"stream\"))",
			"(?<![\\w.])(randf|randi|randf_range|randi_range|randfn|randomize|seed|rand_from_seed)\\s*\\("],
	["signals (push events instead)", "(^|\\n)\\s*signal\\s|\\bemit_signal\\s*\\("],
	["deferred calls", "\\b(call_deferred|set_deferred)\\s*\\("],
	["await", "\\bawait\\b"],
	["file access (sim state is plain data)", "\\b(FileAccess|DirAccess)\\b"],
]

## [label, path prefix]: places where one banned label is allowed. The content
## and scenario loaders legitimately read data/*.json and scenarios/*.json; the
## sim itself never touches files.
const ALLOWED: Array[Array] = [
	["file access (sim state is plain data)", "res://src/core/content/"],
	["file access (sim state is plain data)", "res://src/core/scenario/"],
]


func test_core_and_sim_scripts_are_pure() -> void:
	var paths: Array[String] = []
	for root: String in ROOTS:
		_collect(root, paths)
	assert_gt(paths.size(), 10, "found the core scripts")
	var violations: Array[String] = []
	for path: String in paths:
		var source: String = FileAccess.get_file_as_string(path)
		for hit: String in find_violations(strip_comments_and_strings(source)):
			if not _allowed(hit, path):
				violations.append("%s: %s" % [path, hit])
	assert_eq(violations, [] as Array[String], "\n".join(violations))


func test_scanner_ignores_comments_and_strings() -> void:
	var allowed: Array[String] = [
		"## Views are Nodes; Time.get_ticks_msec() is for the app layer",
		"var text: String = \"OS.get_name() randf() Input\"",
		"var t: String = 'get_tree()'",
		"var doc: String = \"\"\"\nNode\nTime.x\n\"\"\"",
		"var pattern: String = r\"Time.\\d\"",
		"var escaped: String = \"a \\\" Node \\\" b\"",
		"var v: int = world.rng(&\"x\").randi_range(0, 3) + rng.randi() + int(rng.randf())",
		"class_name InputPort",
		"var input_buffer: int = 0  # Input from a belt",
		"var node: int = 3",
		"var signal_strength: int = 2",
		"var price: String = \"$5\"",
		"var text: String = \"FileAccess.open('out/debug.log', FileAccess.WRITE)\"",
	]
	for code: String in allowed:
		assert_eq(find_violations(strip_comments_and_strings(code)), [] as Array[String], "allowed: " + code)


func test_scanner_catches_violations() -> void:
	var banned: Array[String] = [
		"var n: Node = null",
		"extends Node3D",
		"get_tree().quit()",
		"var child: Node3D = $Child",
		"var t: int = Time.get_ticks_msec()",
		"var name: String = OS.get_name()",
		"if Input.is_action_pressed(&\"x\"): pass",
		"var e: InputEventKey",
		"var x: float = randf()",
		"var y: int = randi() % 3",
		"randomize()",
		"seed(4)",
		"var f: int = Engine.get_frames_drawn()",
		"signal changed",
		"call_deferred(\"x\")",
		"await something",
		"var q: String = \"ok\" + str(randi_range(0, 1))",
		"var f: FileAccess = FileAccess.open(\"res://out/debug.log\", FileAccess.WRITE)",
		"for d: String in DirAccess.get_directories_at(\"res://out\"):",
	]
	for code: String in banned:
		assert_gt(find_violations(strip_comments_and_strings(code)).size(), 0, "caught: " + code)


## The labels of every banned pattern found in [param code].
func find_violations(code: String) -> Array[String]:
	var hits: Array[String] = []
	for rule: Array in BANNED:
		var regex: RegEx = RegEx.create_from_string(str(rule[1]))
		for m: RegExMatch in regex.search_all(code):
			var line: int = code.substr(0, m.get_start()).count("\n") + 1
			hits.append("line %d: %s ('%s')" % [line, str(rule[0]), m.get_string().strip_edges()])
	return hits


## [param source] with comments removed and string literals emptied (newlines
## kept, so line numbers still match). Handles '', "", triple quotes, raw
## strings (r"...") and escapes.
func strip_comments_and_strings(source: String) -> String:
	var out: PackedStringArray = []
	var i: int = 0
	var n: int = source.length()
	while i < n:
		var c: String = source[i]
		if c == "#":
			while i < n and source[i] != "\n":
				i += 1
			continue
		if c == "\"" or c == "'":
			var raw: bool = i > 0 and source[i - 1] == "r" and (i < 2 or not _is_ident_char(source[i - 2]))
			var triple: bool = source.substr(i, 3) == c + c + c
			var quote: String = c + c + c if triple else c
			i += quote.length()
			while i < n and source.substr(i, quote.length()) != quote:
				if source[i] == "\\" and not raw:
					i += 1
				elif source[i] == "\n":
					out.append("\n")
				i += 1
			i += quote.length()
			out.append("\"\"")
			continue
		out.append(c)
		i += 1
	return "".join(out)


func _is_ident_char(c: String) -> bool:
	return c == "_" or (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or (c >= "0" and c <= "9")


func _allowed(hit: String, path: String) -> bool:
	for rule: Array in ALLOWED:
		if hit.contains(str(rule[0])) and path.begins_with(str(rule[1])):
			return true
	return false


func _collect(dir_path: String, out: Array[String]) -> void:
	for file: String in DirAccess.get_files_at(dir_path):
		if file.get_extension() == "gd":
			out.append(dir_path.path_join(file))
	for sub: String in DirAccess.get_directories_at(dir_path):
		_collect(dir_path.path_join(sub), out)
