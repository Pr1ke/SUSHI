extends GutTest
## Commands: validation and apply order, when they apply, serialization and the
## type registry.


## Pushes a CounterAddCommand from inside a tick (like RulesSystem will).
class RuleLikeSystem:
	extends SimSystem

	var push_at_tick: int = -1
	var amount: int = 0

	func system_id() -> StringName:
		return &"rule_like"

	func order() -> int:
		return TickOrder.RULES

	func tick(world: SimWorld, _dt_min: float) -> void:
		if world.tick == push_at_tick:
			world.commands.push(CounterAddCommand.new(amount))

	func fast_forward(_world: SimWorld, _dt_min: float) -> void:
		pass


## Same type id as CounterAddCommand, to test duplicate registration.
class DuplicateTypeCommand:
	extends SimCommand

	func type_id() -> StringName:
		return CounterAddCommand.TYPE

	func apply(_world: SimWorld) -> void:
		pass


var _world: SimWorld
var _counter: CounterSystem


func before_each() -> void:
	_world = SimWorld.new(7)
	_counter = CounterSystem.new()
	_world.add_system(_counter)


func _command_events() -> Array[SimEvent]:
	var result: Array[SimEvent] = []
	for e: SimEvent in _world.events.items():
		if e.type == CommandSystem.EVENT_APPLIED or e.type == CommandSystem.EVENT_REJECTED:
			result.append(e)
	return result


func test_commands_apply_in_push_order() -> void:
	for amount: int in [3, 4, 5]:
		_world.commands.push(CounterAddCommand.new(amount))
	_world.step()
	assert_eq(_counter.history, [3, 4, 5] as Array[int])
	assert_eq(_counter.value, 12)
	var events: Array[SimEvent] = _command_events()
	assert_eq(events.size(), 3)
	for i: int in events.size():
		assert_eq(events[i].type, CommandSystem.EVENT_APPLIED)
		assert_eq(DataRead.as_string(events[i].data.get("type")), "counter_add")
		var cmd: CounterAddCommand = events[i].data.get("command")
		var expected: Array[int] = [3, 4, 5]
		assert_eq(cmd.amount, expected[i], "events follow push order")


func test_invalid_command_is_rejected_with_reason_and_the_rest_still_apply() -> void:
	for amount: int in [3, 0, 4]:
		_world.commands.push(CounterAddCommand.new(amount))
	_world.step()
	assert_eq(_counter.history, [3, 4] as Array[int])
	var events: Array[SimEvent] = _command_events()
	var types: Array[StringName] = []
	for e: SimEvent in events:
		types.append(e.type)
	assert_eq(types, [CommandSystem.EVENT_APPLIED, CommandSystem.EVENT_REJECTED, CommandSystem.EVENT_APPLIED] as Array[StringName])
	assert_eq(DataRead.as_string(events[1].data.get("reason")), "amount must not be zero")


func test_validation_sees_effects_of_earlier_commands_in_the_same_tick() -> void:
	_world.commands.push(CounterAddCommand.new(60))
	_world.commands.push(CounterAddCommand.new(50))   # 110 > CAP once the first applied
	_world.commands.push(CounterAddCommand.new(40))   # exactly 100: fine
	_world.step()
	assert_eq(_counter.history, [60, 40] as Array[int])
	assert_eq(_counter.value, 100)
	assert_eq(DataRead.as_string(_command_events()[1].data.get("reason")), "counter would exceed 100")


func test_commands_wait_for_the_next_tick() -> void:
	_world.commands.push(CounterAddCommand.new(9))
	assert_eq(_counter.value, 0, "pushing doesn't apply")
	assert_eq(_world.commands.size(), 1)
	_world.step()
	assert_eq(_counter.value, 9)
	assert_true(_world.commands.is_empty())


func test_commands_run_before_every_other_system() -> void:
	# CounterSystem pushes its token event with the value it sees; the command
	# queued for the spawning tick must already be applied by then.
	for i: int in CounterSystem.SPAWN_EVERY - 1:
		_world.step()
	_world.commands.push(CounterAddCommand.new(5))
	_world.step()
	var spawned: Array[SimEvent] = _world.events.of_type(CounterSystem.EVENT_TOKEN)
	assert_eq(spawned.size(), 1)
	assert_eq(DataRead.as_int(spawned[0].data.get("value")), 5)


func test_command_pushed_during_a_tick_applies_on_the_next_tick() -> void:
	var rules: RuleLikeSystem = RuleLikeSystem.new()
	rules.push_at_tick = 3
	rules.amount = 2
	_world.add_system(rules)
	for i: int in 4:
		_world.step()
	assert_eq(_counter.value, 0, "queued during tick 3, not applied in tick 3")
	assert_eq(_world.commands.size(), 1)
	_world.step()
	assert_eq(_counter.value, 2)


func test_command_round_trips_through_json_and_the_registry() -> void:
	var registry: CommandRegistry = CommandRegistry.new()
	assert_true(registry.register(CounterAddCommand))
	var original: CounterAddCommand = CounterAddCommand.new(17)
	assert_eq(original.to_dict(), {"type": "counter_add", "args": {"amount": 17}})
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(original.to_dict()))
	var copy: SimCommand = SimCommand.from_dict(parsed, registry)
	assert_true(copy is CounterAddCommand)
	var typed: CounterAddCommand = copy as CounterAddCommand
	assert_eq(typed.amount, 17)
	assert_eq(typeof(typed.amount), TYPE_INT)


func test_registry_lists_types_and_creates_commands() -> void:
	var registry: CommandRegistry = CommandRegistry.new()
	registry.register(CounterAddCommand)
	assert_true(registry.has_type(&"counter_add"))
	assert_eq(registry.type_ids(), [&"counter_add"] as Array[StringName])
	assert_true(registry.create(&"counter_add") is CounterAddCommand)
	assert_null(registry.create(&"nope"))


func test_registry_reports_unknown_types() -> void:
	var registry: CommandRegistry = CommandRegistry.new()
	assert_null(registry.from_dict({"type": "no_such_command", "args": {}}))
	assert_push_error("unknown command type 'no_such_command'")


func test_registry_rejects_a_second_class_with_the_same_type() -> void:
	var registry: CommandRegistry = CommandRegistry.new()
	assert_true(registry.register(CounterAddCommand))
	assert_true(registry.register(CounterAddCommand), "registering the same class twice is fine")
	assert_false(registry.register(DuplicateTypeCommand))
	assert_push_error("is used by both")


func test_shared_registry_accepts_test_commands() -> void:
	CommandRegistry.shared().register(CounterAddCommand)
	var cmd: SimCommand = SimCommand.from_dict({"type": "counter_add", "args": {"amount": 1}})
	assert_true(cmd is CounterAddCommand)


func test_queued_commands_round_trip() -> void:
	var registry: CommandRegistry = CommandRegistry.new()
	registry.register(CounterAddCommand)
	var queue: CommandQueue = CommandQueue.new()
	queue.push(CounterAddCommand.new(1))
	queue.push(CounterAddCommand.new(-2))
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(queue.to_dict()))
	var copy: CommandQueue = CommandQueue.from_dict(parsed, registry)
	assert_eq(copy.size(), 2)
	assert_eq(copy.to_dict(), queue.to_dict())
	assert_eq(queue.take_all().size(), 2)
	assert_true(queue.is_empty())


func test_script_catalog_finds_command_and_system_classes() -> void:
	var commands: Array[GDScript] = ScriptCatalog.subclasses_of(&"SimCommand", "res://tests/support/")
	assert_true(commands.has(CounterAddCommand), "finds CounterAddCommand")
	var systems: Array[GDScript] = ScriptCatalog.subclasses_of(&"SimSystem", "res://tests/support/")
	assert_true(systems.has(CounterSystem), "finds CounterSystem")
	var core: Array[GDScript] = ScriptCatalog.subclasses_of(&"SimSystem", "res://src/core/")
	assert_true(core.has(ClockSystem) and core.has(CommandSystem), "finds the core systems")
	assert_false(core.has(SimSystem), "skips the abstract base")
