extends GutTest
## SimWorld: system registry and tick order, RNG streams, serialization and the
## canonical state hash.


## Appends its id to a shared log every tick; slot and id are configurable.
class LogSystem:
	extends SimSystem

	var _id: StringName
	var _slot: int
	var _log: Array[StringName]

	func _init(id: StringName = &"log", slot: int = TickOrder.STATS, run_log: Array[StringName] = []) -> void:
		_id = id
		_slot = slot
		_log = run_log

	func system_id() -> StringName:
		return _id

	func order() -> int:
		return _slot

	func tick(_world: SimWorld, _dt_min: float) -> void:
		_log.append(_id)

	func fast_forward(_world: SimWorld, _dt_min: float) -> void:
		_log.append(_id)


func _run_counter_world(world_seed: int, ticks: int) -> SimWorld:
	var world: SimWorld = SimWorld.new(world_seed)
	world.add_system(CounterSystem.new())
	for i: int in ticks:
		if i % 97 == 5:
			world.commands.push(CounterAddCommand.new(7 if i % 2 == 0 else -3))
		world.step()
	return world


func test_bare_world_has_the_core_systems_in_order() -> void:
	var world: SimWorld = SimWorld.new(1)
	assert_eq(world.system_ids(), [&"commands", &"clock"] as Array[StringName])
	assert_true(world.system(&"clock") is ClockSystem)
	assert_true(world.has_system(&"commands"))
	assert_null(world.system(&"missing"))


func test_systems_run_in_tick_order_whatever_the_add_order() -> void:
	var run_log: Array[StringName] = []
	var world: SimWorld = SimWorld.new(1)
	world.add_system(LogSystem.new(&"stats", TickOrder.STATS, run_log))
	world.add_system(LogSystem.new(&"water_b", TickOrder.WATER, run_log))
	world.add_system(LogSystem.new(&"staff", TickOrder.JOBS + 10, run_log))
	world.add_system(LogSystem.new(&"water_a", TickOrder.WATER, run_log))
	world.add_system(LogSystem.new(&"jobs", TickOrder.JOBS, run_log))
	var expected: Array[StringName] = [&"water_a", &"water_b", &"jobs", &"staff", &"stats"]
	assert_eq(world.system_ids(), [&"commands", &"clock"] + expected)
	world.step()
	assert_eq(run_log, expected, "same slot: ascending id")


func test_duplicate_system_id_is_rejected() -> void:
	var world: SimWorld = SimWorld.new(1)
	world.add_system(LogSystem.new(&"clock", TickOrder.CROPS))
	assert_push_error("already registered")
	assert_eq(world.systems.size(), 2)
	assert_true(world.system(&"clock") is ClockSystem)


func test_create_default_holds_core_systems_and_no_test_systems() -> void:
	var world: SimWorld = SimWorld.create_default(1)
	assert_true(world.has_system(&"commands") and world.has_system(&"clock"))
	assert_false(world.has_system(CounterSystem.ID), "classes under tests/ are never discovered")
	assert_eq(world.system_ids()[0], &"commands")


func test_rng_streams_are_seeded_independent_and_stable() -> void:
	var a: SimWorld = SimWorld.new(99)
	var b: SimWorld = SimWorld.new(99)
	var c: SimWorld = SimWorld.new(100)
	var a_draws: Array[int] = []
	var b_draws: Array[int] = []
	for i: int in 5:
		a_draws.append(a.rng(&"fish").randi())
		b.rng(&"customers").randi()   # draws on another stream must not shift "fish"
		b_draws.append(b.rng(&"fish").randi())
	assert_eq(a_draws, b_draws, "same seed, same stream: same numbers")
	assert_ne(a.rng(&"fish").randi(), a.rng(&"customers").randi(), "streams differ")
	assert_ne(RngStreams.derive_seed(99, &"fish"), RngStreams.derive_seed(100, &"fish"))
	assert_ne(c.rng(&"fish").randi(), SimWorld.new(99).rng(&"fish").randi(), "seed changes the stream")
	assert_same(a.rng(&"fish"), a.rng(&"fish"), "one generator per stream")
	assert_eq(a.rng_streams.stream_names(), [&"customers", &"fish"] as Array[StringName])


func test_to_dict_shape() -> void:
	var world: SimWorld = _run_counter_world(5, 10)
	var data: Dictionary = world.to_dict()
	for key: String in ["seed", "tick", "clock", "entities", "rng", "commands", "systems"]:
		assert_true(data.has(key), "has " + key)
	assert_eq(typeof(data["seed"]), TYPE_STRING, "64-bit values are strings")
	assert_eq(DataRead.as_int(data["seed"]), 5)
	assert_eq(DataRead.as_int(data["tick"]), 10)
	var system_states: Dictionary = data["systems"]
	assert_eq(system_states.keys().size(), 3)
	assert_true(system_states.has("counter"))


func test_load_dict_restores_state_and_the_future() -> void:
	var original: SimWorld = _run_counter_world(11, 1234)
	original.commands.push(CounterAddCommand.new(4))   # still queued when saved
	CommandRegistry.shared().register(CounterAddCommand)
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(original.to_dict()))
	var copy: SimWorld = SimWorld.new(0)
	copy.add_system(CounterSystem.new())
	copy.load_dict(parsed)
	assert_eq(copy.state_hash(), original.state_hash(), "hash survives a JSON round trip")
	assert_eq(copy.world_seed, 11)
	assert_eq(copy.commands.size(), 1)
	for i: int in 800:
		original.step()
		copy.step()
	assert_eq(copy.state_hash(), original.state_hash(), "RNG and queue restored: both continue identically")


func test_from_dict_builds_a_default_world_and_ignores_unknown_systems() -> void:
	var original: SimWorld = _run_counter_world(12, 50)
	var copy: SimWorld = SimWorld.from_dict(original.to_dict())
	assert_push_warning("no system 'counter'")
	assert_eq(copy.tick, 50)
	assert_eq(copy.clock.ticks, original.clock.ticks)
	assert_eq(copy.rng_streams.to_dict(), original.rng_streams.to_dict())


func test_state_hash_changes_with_state() -> void:
	var world: SimWorld = _run_counter_world(1, 10)
	var before: int = world.state_hash()
	assert_eq(world.state_hash(), before, "hashing doesn't change state")
	world.step()
	assert_ne(world.state_hash(), before)


func test_canonical_form_ignores_representation_details() -> void:
	assert_eq(Canonical.hash64({"a": 1, "b": 2}), Canonical.hash64({"b": 2, "a": 1}), "key order")
	assert_eq(Canonical.hash64({5: "x"}), Canonical.hash64({"5": "x"}), "int vs String keys")
	assert_eq(Canonical.hash64([3.0, &"n"]), Canonical.hash64([3, "n"]), "integral floats, StringNames")
	assert_eq(Canonical.hash64(PackedInt32Array([1, 2])), Canonical.hash64([1, 2]), "packed arrays")
	assert_ne(Canonical.hash64({"a": 1}), Canonical.hash64({"a": 2}))
	assert_ne(Canonical.hash64(0.1), Canonical.hash64(0.1 + 1e-15), "full float precision")
	assert_eq(Canonical.to_text({"b": [1.5, {"d": 1, "c": null}], "a": true}),
			'{"a":true,"b":[1.5,{"c":null,"d":1}]}')


func test_canonical_reports_non_json_values() -> void:
	Canonical.to_text({"pos": Vector2i(1, 2)})
	assert_push_error("not JSON-safe")


func test_fast_forward_step_runs_every_system_and_counts_ticks() -> void:
	var run_log: Array[StringName] = []
	var world: SimWorld = SimWorld.new(1)
	world.add_system(LogSystem.new(&"crops", TickOrder.CROPS, run_log))
	var counter: CounterSystem = CounterSystem.new()
	world.add_system(counter)
	var start_clock: int = world.clock.ticks
	world.fast_forward_step(30.0)
	assert_eq(world.tick, 250)
	assert_eq(world.clock.ticks - start_clock, 250)
	assert_eq(run_log, [&"crops"] as Array[StringName])
	assert_eq(counter.ff_steps, 1)
	assert_eq(counter.ticks_seen, 250)


func test_data_read_tolerates_json_shapes() -> void:
	assert_eq(DataRead.as_int(5.0), 5)
	assert_eq(DataRead.as_int("-9223372036854775807"), -9223372036854775807)
	assert_eq(DataRead.as_int("x", 3), 3)
	assert_eq(DataRead.as_int(null, 2), 2)
	assert_eq(DataRead.as_float(2), 2.0)
	assert_eq(DataRead.as_string_name("a"), &"a")
	assert_eq(DataRead.as_dict([1]), {})
	assert_eq(DataRead.as_array({"a": 1}), [])
	assert_true(DataRead.as_bool(true))
