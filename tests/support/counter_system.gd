class_name CounterSystem
extends SimSystem
## Test-only system (M0-02) that exercises the whole sim pipeline: commands
## ([CounterAddCommand]), an RNG stream, entities, events and save state.
## It lives under tests/ so the game never loads it. Delete it once real systems
## cover the same ground.

## Stable id.
const ID: StringName = &"counter"
## RNG stream it draws from.
const RNG_STREAM: StringName = &"counter"
## Spawns a token entity every this many ticks.
const SPAWN_EVERY: int = 500
## Keeps at most this many tokens; older ones are destroyed.
const MAX_TOKENS: int = 3
## Pushed every tick: {"ticks_seen": int}.
const EVENT_TICKED: StringName = &"counter_ticked"
## Pushed when a token spawns (entity = its id): {"value": int}.
const EVENT_TOKEN: StringName = &"counter_token_spawned"

## Changed only by [CounterAddCommand].
var value: int = 0
## Every amount applied, in apply order.
var history: Array[int] = []
## Ticks (and fast-forward tick equivalents) seen.
var ticks_seen: int = 0
## Sum of the RNG draws.
var noise: int = 0
## Live token entity ids, oldest first.
var tokens: Array[int] = []
## Fast-forward steps seen.
var ff_steps: int = 0


## See [method SimSystem.system_id].
func system_id() -> StringName:
	return ID


## See [method SimSystem.order].
func order() -> int:
	return TickOrder.MACHINES


## Counts the tick, draws a random number, spawns a token now and then.
func tick(world: SimWorld, _dt_min: float) -> void:
	ticks_seen += 1
	noise += world.rng(RNG_STREAM).randi_range(0, 99)
	if ticks_seen % SPAWN_EVERY == 0:
		var id: int = world.entities.create(&"counter_token")
		tokens.append(id)
		world.events.push(EVENT_TOKEN, id, {"value": value})
		if tokens.size() > MAX_TOKENS:
			var oldest: int = tokens.pop_front()
			world.entities.destroy(oldest)
	world.events.push(EVENT_TICKED, EntityStore.NONE, {"ticks_seen": ticks_seen})


## Aggregate step: counts the ticks and draws once for the whole step.
func fast_forward(world: SimWorld, dt_min: float) -> void:
	var n: int = GameClock.ticks_from_minutes(dt_min)
	ticks_seen += n
	noise += world.rng(RNG_STREAM).randi_range(0, 99) * n
	ff_steps += 1


## See [method SimSystem.save_state].
func save_state() -> Dictionary:
	return {
		"value": value,
		"history": history.duplicate(),
		"ticks_seen": ticks_seen,
		"noise": noise,
		"tokens": tokens.duplicate(),
		"ff_steps": ff_steps,
	}


## See [method SimSystem.load_state].
func load_state(data: Dictionary) -> void:
	value = DataRead.as_int(data.get("value"))
	ticks_seen = DataRead.as_int(data.get("ticks_seen"))
	noise = DataRead.as_int(data.get("noise"))
	ff_steps = DataRead.as_int(data.get("ff_steps"))
	history = _ints(DataRead.as_array(data.get("history")))
	tokens = _ints(DataRead.as_array(data.get("tokens")))


static func _ints(list: Array) -> Array[int]:
	var result: Array[int] = []
	for item: Variant in list:
		result.append(DataRead.as_int(item))
	return result
