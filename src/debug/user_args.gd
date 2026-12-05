class_name UserArgs
extends RefCounted
## Reads the game's own command-line arguments: the ones after `--`, as in
## `godot --path . -- --shot=out/screens/a.png --quit`.
##
## Every function takes an optional argument list so tests can pass their own;
## an empty list means OS.get_cmdline_user_args().


## Value of `--<name>=<value>`, or `default` when the argument is absent.
static func get_value(name: String, default: String = "", args: PackedStringArray = PackedStringArray()) -> String:
	var prefix: String = "--%s=" % name
	for arg: String in _args_or_os(args):
		if arg.begins_with(prefix):
			return arg.substr(prefix.length())
	return default


## Integer value of `--<name>=<n>`, or `default` when absent or not an integer.
static func get_int(name: String, default: int, args: PackedStringArray = PackedStringArray()) -> int:
	var text: String = get_value(name, "", args)
	return text.to_int() if text.is_valid_int() else default


## True when the bare flag `--<name>` (or `--<name>=...`) is present.
static func has_flag(name: String, args: PackedStringArray = PackedStringArray()) -> bool:
	var flag: String = "--" + name
	for arg: String in _args_or_os(args):
		if arg == flag or arg.begins_with(flag + "="):
			return true
	return false


## Parses "x,y" (or "x y": a PowerShell session turns `52,122` into `52 122`)
## into a Vector2. Returns `default` when the text doesn't parse.
static func parse_vector2(text: String, default: Vector2) -> Vector2:
	var parts: PackedStringArray = text.replace(",", " ").split(" ", false)
	if parts.size() != 2 or not parts[0].is_valid_float() or not parts[1].is_valid_float():
		return default
	return Vector2(parts[0].to_float(), parts[1].to_float())


static func _args_or_os(args: PackedStringArray) -> PackedStringArray:
	return args if not args.is_empty() else OS.get_cmdline_user_args()
