class_name EventQueue
extends RefCounted
## The events of the current tick (TECH §3.5).
##
## [method SimWorld.step] calls [method begin_tick] first, which discards
## whatever the previous tick left behind, so events never pile up when nobody
## drains them (headless runs, fast-forward). Within a tick, systems push with
## [method push] and later systems read with [method items] or [method of_type].
## [SimDriver] calls [method drain] after every tick and hands the batch to views.

var _items: Array[SimEvent] = []
var _tick: int = 0


## Starts tick [param tick]: clears the events left over from the previous tick.
func begin_tick(tick: int) -> void:
	_items.clear()
	_tick = tick


## Pushes an event for the current tick and returns it.
func push(type: StringName, entity: int = EntityStore.NONE, data: Dictionary = {}) -> SimEvent:
	var event: SimEvent = SimEvent.new(type, entity, data, _tick)
	_items.append(event)
	return event


## The events pushed so far this tick, in push order. Don't modify the array.
func items() -> Array[SimEvent]:
	return _items


## The events of [param type] pushed so far this tick, in push order.
func of_type(type: StringName) -> Array[SimEvent]:
	var result: Array[SimEvent] = []
	for event: SimEvent in _items:
		if event.type == type:
			result.append(event)
	return result


## Number of events pushed so far this tick.
func size() -> int:
	return _items.size()


## True when no event was pushed this tick (or all were drained).
func is_empty() -> bool:
	return _items.is_empty()


## Returns this tick's events and empties the queue.
func drain() -> Array[SimEvent]:
	var drained: Array[SimEvent] = _items
	_items = []
	return drained
