extends GutTest
## Determinism (TECH §3.7, §10): the same seed and the same command list give the
## same state hash after 10,000 ticks; a different seed or command list doesn't.

## Ticks per run (M0-02 acceptance).
const TICKS: int = 10000
## Tick at which the save-and-reload test serializes the world.
const SAVE_AT_TICK: int = 5000


## A command list: [tick, amount] pairs, including some the sim will reject.
func _command_log() -> Array:
	var entries: Array = []
	var amounts: Array[int] = [5, 12, -3, 0, 40, -20, 70, 9, -100, 2]
	for i: int in 60:
		entries.append([i * 163 + 11, amounts[i % amounts.size()]])
	return entries


## Runs a fresh world for TICKS ticks, pushing each logged command before its tick.
func _run(world_seed: int, command_log: Array) -> SimWorld:
	var world: SimWorld = SimWorld.new(world_seed)
	world.add_system(CounterSystem.new())
	var next: int = 0
	for t: int in TICKS:
		while next < command_log.size() and DataRead.as_int(command_log[next][0]) == t:
			world.commands.push(CounterAddCommand.new(DataRead.as_int(command_log[next][1])))
			next += 1
		world.step()
	return world


func test_same_seed_and_commands_give_the_same_hash() -> void:
	var a: SimWorld = _run(20261205, _command_log())
	var b: SimWorld = _run(20261205, _command_log())
	gut.p("state_hash after %d ticks: %d" % [TICKS, a.state_hash()])
	assert_eq(a.tick, TICKS)
	assert_eq(a.state_hash(), b.state_hash())
	var counter: CounterSystem = a.system(CounterSystem.ID) as CounterSystem
	assert_gt(counter.history.size(), 10, "commands really applied")
	assert_lt(counter.history.size(), _command_log().size(), "and some were rejected")
	assert_gt(a.entities.count(), 0, "entities were created")


func test_different_seed_gives_a_different_hash() -> void:
	assert_ne(_run(1, _command_log()).state_hash(), _run(2, _command_log()).state_hash())


func test_different_commands_give_a_different_hash() -> void:
	var changed: Array = _command_log()
	changed[3] = [changed[3][0], 6]
	assert_ne(_run(7, _command_log()).state_hash(), _run(7, changed).state_hash())


func test_command_log_survives_serialization() -> void:
	# Write the log as JSON command dicts, read it back through the registry, and
	# replay it: same hash as the original run (this is what scenarios do).
	CommandRegistry.shared().register(CounterAddCommand)
	var entries: Array = []
	for entry: Array in _command_log():
		entries.append({"tick": entry[0], "command": CounterAddCommand.new(DataRead.as_int(entry[1])).to_dict()})
	var parsed: Array = JSON.parse_string(JSON.stringify(entries))
	var replay: Array = []
	for item: Variant in parsed:
		var dict: Dictionary = DataRead.as_dict(item)
		var cmd: CounterAddCommand = SimCommand.from_dict(DataRead.as_dict(dict.get("command"))) as CounterAddCommand
		replay.append([DataRead.as_int(dict.get("tick")), cmd.amount])
	assert_eq(_run(5, replay).state_hash(), _run(5, _command_log()).state_hash())


func test_save_and_reload_midway_does_not_change_the_outcome() -> void:
	CommandRegistry.shared().register(CounterAddCommand)
	var straight: SimWorld = _run(31, _command_log())
	# Same run, but serialized to JSON and reloaded at tick 5000.
	var command_log: Array = _command_log()
	var world: SimWorld = SimWorld.new(31)
	world.add_system(CounterSystem.new())
	var next: int = 0
	for t: int in TICKS:
		if t == SAVE_AT_TICK:
			var parsed: Dictionary = JSON.parse_string(JSON.stringify(world.to_dict()))
			world = SimWorld.new(0)
			world.add_system(CounterSystem.new())
			world.load_dict(parsed)
		while next < command_log.size() and DataRead.as_int(command_log[next][0]) == t:
			world.commands.push(CounterAddCommand.new(DataRead.as_int(command_log[next][1])))
			next += 1
		world.step()
	assert_eq(world.state_hash(), straight.state_hash())
