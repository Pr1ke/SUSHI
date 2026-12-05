class_name CommandQueue
extends RefCounted
## Commands waiting for the next tick, first in, first out (TECH §3.4).
##
## [method SimDriver.push_command] and systems (RulesSystem, for example) call
## [method push]. [CommandSystem] takes the whole queue at the start of each
## tick, so commands pushed while a tick runs are applied on the next one.

var _pending: Array[SimCommand] = []


## Queues [param command] for the next tick.
func push(command: SimCommand) -> void:
	if command == null:
		push_error("CommandQueue.push: command is null")
		return
	_pending.append(command)


## Removes and returns every queued command, oldest first.
func take_all() -> Array[SimCommand]:
	var taken: Array[SimCommand] = _pending
	_pending = []
	return taken


## Number of queued commands.
func size() -> int:
	return _pending.size()


## True when nothing is queued.
func is_empty() -> bool:
	return _pending.is_empty()


## The queued commands, oldest first. Don't modify the array.
func pending() -> Array[SimCommand]:
	return _pending


## Serializes the queued commands (they are part of the state: a save made
## between frames must still apply them).
func to_dict() -> Dictionary:
	var list: Array = []
	for command: SimCommand in _pending:
		list.append(command.to_dict())
	return {"pending": list}


## Restores a queue from [method to_dict] output. Unknown command types are
## reported and skipped.
static func from_dict(data: Dictionary, registry: CommandRegistry = null) -> CommandQueue:
	var queue: CommandQueue = CommandQueue.new()
	var reg: CommandRegistry = registry if registry != null else CommandRegistry.shared()
	var list: Array = DataRead.as_array(data.get("pending"))
	for entry: Variant in list:
		var command: SimCommand = reg.from_dict(DataRead.as_dict(entry))
		if command != null:
			queue.push(command)
	return queue
