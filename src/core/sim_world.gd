class_name SimWorld
extends RefCounted
## The whole simulation: plain data advanced one fixed tick at a time (TECH §3.1).
##
## [codeblock]
## var world: SimWorld = SimWorld.create_default(1234)  # every system under res://src/sim/
## world.commands.push(some_command)                    # applied at the start of the next step
## world.step()                                         # one tick = 0.12 game minutes
## world.events.items()                                 # what happened in that tick
## var h: int = world.state_hash()                      # same seed + same commands → same hash
## [/codeblock]
## [method SimWorld.new] builds a bare world with only the core systems
## ([CommandSystem], [ClockSystem]); tests add the systems they need with
## [method add_system]. Systems always run in [TickOrder], whatever order they
## were added in.
##
## Adding a world-level field (content, grid, economy...): declare it, create it
## in [method _init], and, if it holds state, add it to [method to_dict] and
## [method load_dict]. State that belongs to one system lives in that system and
## is saved through its [method SimSystem.save_state] instead.

## Folder searched for systems by [method create_default].
const SYSTEMS_ROOT: String = "res://src/sim/"

## The world seed. Every RNG stream derives from it. (Not called [code]seed[/code]:
## that would shadow the global function.)
var world_seed: int = 0
## Ticks run since the world was created. During a tick it is that tick's index
## (0 for the first tick); [method step] increments it at the end.
var tick: int = 0
## Game calendar time.
var clock: GameClock
## Entity id allocation and kinds.
var entities: EntityStore
## Events of the current tick.
var events: EventQueue
## Commands waiting for the next tick.
var commands: CommandQueue
## Per-stream RNGs. Use [method rng].
var rng_streams: RngStreams
## Registered systems in tick order. Read-only: use [method add_system].
var systems: Array[SimSystem] = []
## Read-only content definitions from data/ ([ContentDB]). Shared by every world
## and not state: never saved or hashed. Set from [method ContentDB.shared].
var content: ContentDB
## The maps by id ([WorldGrid]): the farm ([code]&"farm"[/code]) and, later, one
## interior per restaurant. Every map simulates; only the view switches. Use
## [method map] and [method add_map]. A new game gets its maps from [NewGame];
## a bare world has none (and then saves no [code]"maps"[/code] key).
var maps: Dictionary[StringName, WorldGrid] = {}

var _systems_by_id: Dictionary[StringName, SimSystem] = {}


## Creates a bare world for [param p_seed] at day 1, 06:00, with only the core
## systems. Use [method create_default] for a full game world.
func _init(p_seed: int = 0) -> void:
	world_seed = p_seed
	clock = GameClock.new()
	entities = EntityStore.new()
	events = EventQueue.new()
	commands = CommandQueue.new()
	rng_streams = RngStreams.new(p_seed)
	content = ContentDB.shared()
	add_system(CommandSystem.new())
	add_system(ClockSystem.new())


## A world with the core systems plus every non-abstract [SimSystem] subclass
## under [constant SYSTEMS_ROOT]. [param p_content] replaces the shared content
## (tests, debug); null keeps [method ContentDB.shared].
static func create_default(p_seed: int, p_content: ContentDB = null) -> SimWorld:
	var world: SimWorld = SimWorld.new(p_seed)
	if p_content != null:
		world.content = p_content
	for script: GDScript in ScriptCatalog.subclasses_of(&"SimSystem", SYSTEMS_ROOT):
		var instance: Object = script.new()
		world.add_system(instance as SimSystem)
	return world


## Rebuilds a world from [method to_dict] output: [method create_default] with the
## saved seed, then [method load_dict].
static func from_dict(data: Dictionary) -> SimWorld:
	var world: SimWorld = SimWorld.create_default(DataRead.as_int(data.get("seed", 0)))
	world.load_dict(data)
	return world


## Registers [param new_system] in its tick-order slot (ties: ascending id). Reports
## an error and ignores it when its id is empty or already taken.
func add_system(new_system: SimSystem) -> void:
	var id: StringName = new_system.system_id()
	if id.is_empty() or _systems_by_id.has(id):
		push_error("SimWorld.add_system: system id '%s' is empty or already registered" % id)
		return
	var index: int = systems.size()
	for i: int in systems.size():
		if _runs_before(new_system, systems[i]):
			index = i
			break
	systems.insert(index, new_system)
	_systems_by_id[id] = new_system


## The system with [param id], or null. Cast it to call its query methods:
## [code]world.system(&"water") as WaterSystem[/code].
func system(id: StringName) -> SimSystem:
	return _systems_by_id.get(id, null)


## True when a system with [param id] is registered.
func has_system(id: StringName) -> bool:
	return _systems_by_id.has(id)


## The map [param id] ([code]&"farm"[/code]), or null.
func map(id: StringName) -> WorldGrid:
	return maps.get(id, null)


## Adds [param grid] under its [member WorldGrid.id], replacing a map with the
## same id.
func add_map(grid: WorldGrid) -> void:
	maps[grid.id] = grid


## The map ids, sorted.
func map_ids() -> Array[StringName]:
	var names: Array[String] = []
	for id: StringName in maps:
		names.append(String(id))
	names.sort()
	var out: Array[StringName] = []
	for name: String in names:
		out.append(StringName(name))
	return out


## The ids of the registered systems, in tick order.
func system_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for s: SimSystem in systems:
		ids.append(s.system_id())
	return ids


## The random number generator of [param stream] (see [RngStreams]). The only
## source of randomness the sim may use.
func rng(stream: StringName) -> RandomNumberGenerator:
	return rng_streams.get_stream(stream)


## Runs one tick: clears the previous tick's events, then runs every system in
## tick order (commands first, then the clock, ...), then increments [member tick].
func step() -> void:
	events.begin_tick(tick)
	for s: SimSystem in systems:
		s.tick(self, GameClock.TICK_MINUTES)
	tick += 1


## Runs one coarse fast-forward step of [param minutes] game minutes (TECH §7):
## every system's [method SimSystem.fast_forward], then [member tick] advances by
## the equivalent number of ticks. [param minutes] should be a whole number of
## ticks (30 minutes = 250 ticks).
func fast_forward_step(minutes: float = 30.0) -> void:
	var n: int = GameClock.ticks_from_minutes(minutes)
	assert(n > 0, "SimWorld.fast_forward_step: minutes must cover at least one tick")
	events.begin_tick(tick)
	for s: SimSystem in systems:
		s.fast_forward(self, minutes)
	tick += n


## A stable 64-bit hash of the whole state ([method to_dict] in [Canonical] form).
## Same seed and same commands give the same hash, on the same build.
func state_hash() -> int:
	return Canonical.hash64(to_dict())


## The whole state as JSON-safe data. 64-bit values (the seed, RNG states) are
## decimal strings, because JSON numbers lose precision above 2^53. Events are
## not included: they are not state.
func to_dict() -> Dictionary:
	var system_states: Dictionary = {}
	for s: SimSystem in systems:
		system_states[String(s.system_id())] = s.save_state()
	var out: Dictionary = {
		"seed": str(world_seed),
		"tick": tick,
		"clock": clock.to_dict(),
		"entities": entities.to_dict(),
		"rng": rng_streams.to_dict(),
		"commands": commands.to_dict(),
		"systems": system_states,
	}
	# Only worlds with maps write the key, so map-less worlds (and saves made
	# before maps existed) keep their hash.
	if not maps.is_empty():
		var map_list: Array = []
		for id: StringName in map_ids():
			map_list.append(maps[id].to_dict())
		out["maps"] = map_list
	return out


## Loads [method to_dict] output into this world, which must already have its
## systems. Each registered system gets its saved entry through
## [method SimSystem.load_state]; a system without an entry keeps its current
## state. Entries for systems this world doesn't have are reported and ignored.
func load_dict(data: Dictionary) -> void:
	world_seed = DataRead.as_int(data.get("seed", 0))
	tick = DataRead.as_int(data.get("tick", 0))
	clock = GameClock.from_dict(DataRead.as_dict(data.get("clock")))
	entities = EntityStore.from_dict(DataRead.as_dict(data.get("entities")))
	rng_streams = RngStreams.from_dict(world_seed, DataRead.as_dict(data.get("rng")))
	commands = CommandQueue.from_dict(DataRead.as_dict(data.get("commands")))
	events = EventQueue.new()
	maps = {}
	for entry: Variant in DataRead.as_array(data.get("maps")):
		add_map(WorldGrid.from_dict(DataRead.as_dict(entry)))
	var system_states: Dictionary = DataRead.as_dict(data.get("systems"))
	for key: Variant in system_states:
		var id: StringName = StringName(str(key))
		if not _systems_by_id.has(id):
			push_warning("SimWorld.load_dict: no system '%s' in this world; its saved state is ignored" % id)
			continue
		_systems_by_id[id].load_state(DataRead.as_dict(system_states[key]))


static func _runs_before(a: SimSystem, b: SimSystem) -> bool:
	if a.order() != b.order():
		return a.order() < b.order()
	return String(a.system_id()) < String(b.system_id())
