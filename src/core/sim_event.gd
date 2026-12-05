class_name SimEvent
extends RefCounted
## Something that happened during a tick (TECH §3.5). Systems push events with
## [method EventQueue.push]; late systems (alerts, stats) read them in the same
## tick, and views receive them through [signal SimDriver.ticks_advanced].
## Events are never saved: anything that must persist belongs in state.

## What happened, for example [code]&"hour_started"[/code] or [code]&"command_rejected"[/code].
var type: StringName
## The entity it concerns, or [constant EntityStore.NONE].
var entity: int
## Extra details. Use String keys. Not saved, so it may hold object references.
var data: Dictionary
## The tick it was pushed in ([member SimWorld.tick] during that tick).
var tick: int


## Creates an event. [EventQueue] fills in [param p_tick].
func _init(p_type: StringName = &"", p_entity: int = EntityStore.NONE, p_data: Dictionary = {}, p_tick: int = 0) -> void:
	type = p_type
	entity = p_entity
	data = p_data
	tick = p_tick


## Readable form for logs and test messages.
func _to_string() -> String:
	return "SimEvent(%s, entity=%d, tick=%d, %s)" % [type, entity, tick, data]
