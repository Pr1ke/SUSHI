class_name ConsoleRegistry
extends RefCounted
## The debug console's commands by name, plus line parsing and dispatch.
## [codeblock]
## var reg: ConsoleRegistry = ConsoleRegistry.shared()   # every ConsoleCommand under res://src/
## var reply: ConsoleReply = reg.execute("ff 1d", ctx)
## reg.complete("sp")                                    # ["speed", "spawn"] sorted
## [/codeblock]
## [method shared] finds every non-abstract [ConsoleCommand] subclass under
## [constant COMMANDS_ROOT] through [ScriptCatalog], so a new command is one new
## file. Tests build their own registry with [method ConsoleRegistry.new] and
## [method register].

## Folder searched for console commands by [method shared].
const COMMANDS_ROOT: String = "res://src/"

static var _shared: ConsoleRegistry = null

var _commands: Dictionary[String, ConsoleCommand] = {}


## The registry the game uses: every console command under [constant COMMANDS_ROOT].
static func shared() -> ConsoleRegistry:
	if _shared == null:
		_shared = ConsoleRegistry.new()
		for script: GDScript in ScriptCatalog.subclasses_of(&"ConsoleCommand", COMMANDS_ROOT):
			var instance: Object = script.new()
			_shared.register(instance as ConsoleCommand)
	return _shared


## Adds [param command]. Returns false (and reports an error) when it is null,
## its name is empty, has spaces or upper case, or is already taken.
func register(command: ConsoleCommand) -> bool:
	if command == null:
		push_error("ConsoleRegistry.register: not a ConsoleCommand")
		return false
	var name: String = command.command_name()
	if name.is_empty() or name.contains(" ") or name != name.to_lower():
		push_error("ConsoleRegistry.register: bad command name '%s' (lower case, no spaces)" % name)
		return false
	if _commands.has(name):
		if _commands[name].get_script() == command.get_script():
			return true
		push_error("ConsoleRegistry.register: command '%s' is defined twice" % name)
		return false
	_commands[name] = command
	return true


## The command called [param name] (case-insensitive), or null.
func find(name: String) -> ConsoleCommand:
	return _commands.get(name.to_lower(), null)


## Every command name, sorted.
func names() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for name: String in _commands:
		out.append(name)
	out.sort()
	return out


## Command names starting with [param prefix] (case-insensitive), sorted.
func complete(prefix: String) -> PackedStringArray:
	var p: String = prefix.strip_edges().to_lower()
	var out: PackedStringArray = PackedStringArray()
	for name: String in names():
		if name.begins_with(p):
			out.append(name)
	return out


## Parses and runs one console line against [param ctx]. An empty line is a
## successful no-op; an unknown command fails with a hint.
func execute(line: String, ctx: ConsoleContext) -> ConsoleReply:
	var words: PackedStringArray = ConsoleArgs.tokenize(line)
	if words.is_empty():
		return ConsoleReply.ok("")
	var command: ConsoleCommand = find(words[0])
	if command == null:
		var hint: PackedStringArray = complete(words[0].substr(0, 2))
		var suggestion: String = " Did you mean: %s?" % ", ".join(hint) if not hint.is_empty() else ""
		return ConsoleReply.fail("Unknown command '%s'.%s Type 'help' for the list." % [words[0], suggestion])
	ctx.registry = self
	return command.run(ctx, words.slice(1))
