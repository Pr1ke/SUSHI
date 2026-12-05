class_name CommandRegistry
extends RefCounted
## Maps command type names to command classes, so command logs (scenarios,
## replays, saved queues) can be turned back into [SimCommand] objects.
##
## [method shared] is filled automatically with every [SimCommand] subclass under
## [constant COMMANDS_ROOT]; a new command class needs no registration line.
## Tests register their own command classes explicitly:
## [codeblock]
## CommandRegistry.shared().register(CounterAddCommand)
## var cmd: SimCommand = SimCommand.from_dict({"type": "counter_add", "args": {"amount": 3}})
## [/codeblock]

## Folder searched for command classes by [method shared].
const COMMANDS_ROOT: String = "res://src/"

static var _shared: CommandRegistry = null

var _scripts: Dictionary[StringName, GDScript] = {}


## The registry used by default: every SimCommand subclass under [constant COMMANDS_ROOT].
static func shared() -> CommandRegistry:
	if _shared == null:
		_shared = CommandRegistry.new()
		for script: GDScript in ScriptCatalog.subclasses_of(&"SimCommand", COMMANDS_ROOT):
			_shared.register(script)
	return _shared


## Registers a command class. Reads its type id from a fresh instance. Returns
## false (and reports an error) when another class already uses that id.
func register(script: GDScript) -> bool:
	var instance: Object = script.new()
	var probe: SimCommand = instance as SimCommand
	if probe == null:
		push_error("CommandRegistry.register: %s does not extend SimCommand" % script.resource_path)
		return false
	var type: StringName = probe.type_id()
	if type.is_empty():
		push_error("CommandRegistry.register: %s has an empty type_id()" % script.resource_path)
		return false
	if _scripts.has(type):
		if _scripts[type] == script:
			return true
		push_error("CommandRegistry.register: type '%s' is used by both %s and %s"
				% [type, _scripts[type].resource_path, script.resource_path])
		return false
	_scripts[type] = script
	return true


## True when [param type] is registered.
func has_type(type: StringName) -> bool:
	return _scripts.has(type)


## Registered type names, sorted.
func type_ids() -> Array[StringName]:
	var names: Array[String] = []
	for type: StringName in _scripts:
		names.append(String(type))
	names.sort()
	var result: Array[StringName] = []
	for name: String in names:
		result.append(StringName(name))
	return result


## A new, argument-less command of [param type], or null when unknown.
func create(type: StringName) -> SimCommand:
	if not _scripts.has(type):
		return null
	var instance: Object = _scripts[type].new()
	return instance as SimCommand


## Rebuilds a command from [method SimCommand.to_dict] output. Returns null and
## reports an error when the type is unknown.
func from_dict(data: Dictionary) -> SimCommand:
	var type: StringName = DataRead.as_string_name(data.get("type"))
	var command: SimCommand = create(type)
	if command == null:
		push_error("CommandRegistry: unknown command type '%s'" % type)
		return null
	var args: Dictionary = DataRead.as_dict(data.get("args"))
	command.args_from_dict(args)
	return command
