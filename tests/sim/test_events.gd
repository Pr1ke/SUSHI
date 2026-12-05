extends GutTest
## Events: visible during and after their tick, cleared at the start of the next
## tick (never piling up), drained in order.


## Records how many counter events it saw in its own tick (runs after CounterSystem).
class LateReaderSystem:
	extends SimSystem

	var seen_per_tick: Array[int] = []

	func system_id() -> StringName:
		return &"late_reader"

	func order() -> int:
		return TickOrder.ALERTS

	func tick(world: SimWorld, _dt_min: float) -> void:
		seen_per_tick.append(world.events.of_type(CounterSystem.EVENT_TICKED).size())

	func fast_forward(_world: SimWorld, _dt_min: float) -> void:
		pass


var _world: SimWorld


func before_each() -> void:
	_world = SimWorld.new(3)
	_world.add_system(CounterSystem.new())


func test_events_of_a_tick_are_visible_after_step_and_stamped() -> void:
	_world.step()
	var ticked: Array[SimEvent] = _world.events.of_type(CounterSystem.EVENT_TICKED)
	assert_eq(ticked.size(), 1)
	assert_eq(ticked[0].tick, 0, "stamped with the tick index")
	assert_eq(ticked[0].data, {"ticks_seen": 1})
	assert_eq(ticked[0].entity, EntityStore.NONE)


func test_events_are_cleared_at_the_start_of_each_tick() -> void:
	for i: int in 5:
		_world.step()
	var ticked: Array[SimEvent] = _world.events.of_type(CounterSystem.EVENT_TICKED)
	assert_eq(ticked.size(), 1, "undrained events don't pile up")
	assert_eq(ticked[0].tick, 4)


func test_drain_returns_events_in_push_order_and_empties_the_queue() -> void:
	_world.events.begin_tick(42)
	_world.events.push(&"a")
	_world.events.push(&"b", 5, {"x": 1})
	_world.events.push(&"a")
	var drained: Array[SimEvent] = _world.events.drain()
	var types: Array[StringName] = []
	for e: SimEvent in drained:
		types.append(e.type)
	assert_eq(types, [&"a", &"b", &"a"] as Array[StringName])
	assert_eq(drained[1].entity, 5)
	assert_eq(drained[1].tick, 42)
	assert_true(_world.events.is_empty())
	assert_eq(_world.events.size(), 0)


func test_later_systems_see_earlier_events_in_the_same_tick() -> void:
	var reader: LateReaderSystem = LateReaderSystem.new()
	_world.add_system(reader)
	for i: int in 3:
		_world.step()
	assert_eq(reader.seen_per_tick, [1, 1, 1] as Array[int])


func test_entity_events_carry_the_entity_id() -> void:
	for i: int in CounterSystem.SPAWN_EVERY:
		_world.step()
	var spawned: Array[SimEvent] = _world.events.of_type(CounterSystem.EVENT_TOKEN)
	assert_eq(spawned.size(), 1)
	assert_eq(_world.entities.kind_of(spawned[0].entity), &"counter_token")
