class_name CommandSystem
extends SimSystem
## Slot 1 of the tick order: applies the queued commands (TECH §3.3, §3.4).
##
## Takes the whole [member SimWorld.commands] queue, then validates and applies
## each command in push order. Pushes [constant EVENT_APPLIED] or
## [constant EVENT_REJECTED] for each one; their data holds [code]"type"[/code]
## (String), [code]"command"[/code] (the [SimCommand]) and, when rejected,
## [code]"reason"[/code] (String). Built into every [SimWorld].

## Pushed after a command was applied.
const EVENT_APPLIED: StringName = &"command_applied"
## Pushed when a command failed validation and was dropped.
const EVENT_REJECTED: StringName = &"command_rejected"


## See [method SimSystem.system_id].
func system_id() -> StringName:
	return &"commands"


## See [method SimSystem.order].
func order() -> int:
	return TickOrder.COMMANDS


## Applies the queued commands.
func tick(world: SimWorld, _dt_min: float) -> void:
	_apply_queued(world)


## Applies the queued commands (rules queue them during fast-forward too).
func fast_forward(world: SimWorld, _dt_min: float) -> void:
	_apply_queued(world)


func _apply_queued(world: SimWorld) -> void:
	for command: SimCommand in world.commands.take_all():
		var type: String = String(command.type_id())
		var reason: String = command.validate(world)
		if reason.is_empty():
			command.apply(world)
			world.events.push(EVENT_APPLIED, EntityStore.NONE, {"type": type, "command": command})
		else:
			world.events.push(EVENT_REJECTED, EntityStore.NONE,
					{"type": type, "command": command, "reason": reason})
