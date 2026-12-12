class_name MachineView
extends Node3D
## The farm processing machines of one map (M1-08, design §5, TECH §5): each
## `fillet_station` / `rice_mill` structure drawn with its model, a working
## motion while the machine runs (the board bobs, the wheel spins), a status
## icon over a stopped machine and a crate pop on
## [constant MachineSystem.EVENT_BATCH_DONE].
##
## It listens, it does not poll (like [DockView]): models are rebuilt on world
## changes and structure events; the status icon follows
## [constant MachineSystem.EVENT_STATUS]; the pops fly on
## [constant MachineSystem.EVENT_BATCH_DONE].
##
##     var machines: MachineView = MachineView.new()
##     machines.map_id = &"farm"
##     world_view.add_child(machines)      # follows SimDriver by itself

## Structure def id -> model name (ART §5 machine names).
const MODELS: Dictionary[StringName, String] = {
	&"fillet_station": "machine_fillet_station",
	&"rice_mill": "machine_rice_mill",
}
## Icon shown when a machine has no input or no operator (ART §9: triangle).
const WARN_ICON: String = "res://assets/icons/ui/status_warning.svg"
## Icon shown when the output is full or the machine is broken (§9: octagon).
const STOP_ICON: String = "res://assets/icons/ui/status_stopped.svg"
## Height of the status icon above the machine footprint (m).
const ICON_HEIGHT: float = 1.6
## Taller machines carry their icon higher, clear of the model (def id → metres).
const ICON_HEIGHTS: Dictionary[StringName, float] = {&"rice_mill": 2.5}
## Crates popping at most; the extras are dropped.
const MAX_POPS: int = 6
## Seconds a pop takes to rise and go away.
const POP_SECONDS: float = 0.8
## Metres a pop rises.
const POP_RISE: float = 0.8
## The board bobs this far (m) at this frequency (Hz) while working.
const BOARD_BOB: float = 0.02
const BOARD_HZ: float = 2.0
## Degrees the wheel spins per second while working.
const WHEEL_SPIN: float = 180.0
## Statuses that show the warning icon.
const WARN_STATUSES: Array[StringName] = [MachineState.NO_INPUT, MachineState.NO_STAFF]
## Statuses that show the stopped icon.
const STOP_STATUSES: Array[StringName] = [MachineState.OUTPUT_FULL, MachineState.BROKEN]

## The map drawn.
@export var map_id: StringName = &"farm"

var _world: SimWorld = null
var _terrain: WorldGridTerrainSource = null
## The model nodes by structure id.
var _models: Dictionary[int, Node3D] = {}
## Last known status per machine (from `machine_status`).
var _statuses: Dictionary[int, StringName] = {}
## The status sprites by structure id.
var _icons: Dictionary[int, Sprite3D] = {}
## The pops in flight (parallel arrays, in spawn order).
var _pop_nodes: Array[Node3D] = []
var _pop_from: Array[Vector3] = []
var _pop_t: Array[float] = []
var _warn_texture: Texture2D = null
var _stop_texture: Texture2D = null
## Seconds since the start, for the working motion phases.
var _clock: float = 0.0


func _ready() -> void:
	_warn_texture = load(WARN_ICON) as Texture2D
	_stop_texture = load(STOP_ICON) as Texture2D
	SimDriver.world_changed.connect(show_world)
	SimDriver.ticks_advanced.connect(_on_ticks_advanced)
	show_world(SimDriver.world)


func _process(delta: float) -> void:
	_clock += delta
	_animate_working(delta)
	update_pops(minf(delta, 0.1))


## Draws the machines of [param world]'s map (none when it has no such map).
func show_world(world: SimWorld) -> void:
	_world = world
	_terrain = WorldGridTerrainSource.new(world, map_id) if world != null else null
	_statuses.clear()
	rebuild()


## Rebuilds every machine model and status icon from the grid.
func rebuild() -> void:
	for child: Node in get_children():
		child.free()
	_models.clear()
	_icons.clear()
	_clear_pops()
	var grid: WorldGrid = _world.map(map_id) if _world != null else null
	if grid == null:
		return
	var machines: MachineSystem = MachineSystem.of(_world)
	for s: PlacedStructure in grid.structures():
		if not draws(s.def_id):
			continue
		var model: Node3D = _place(s)
		if model == null:
			continue
		_models[s.id] = model
		# Seed the status from the sim: a world shown mid-run (a load, a
		# scenario's advance) has no machine_status events for what it is now.
		var m: MachineState = machines.machine(s.id) if machines != null else null
		if m != null:
			_statuses[s.id] = m.status
		_read_status(s.id)


## True when this view draws [param def_id], so [StructurePlaceholders] skips
## it the way it skips the docks of [method DockView.draws].
static func draws(def_id: StringName) -> bool:
	return MODELS.has(def_id) and ModelLibrary.exists(MODELS[def_id])


## Number of machine models drawn (tests).
func model_count() -> int:
	return _models.size()


## The model node of structure [param id], or null.
func model_of(id: int) -> Node3D:
	return _models.get(id, null)


## The status icon texture of structure [param id], or null when hidden (tests
## and status readers).
func icon_texture_of(id: int) -> Texture2D:
	var status: StringName = _statuses.get(id, &"")
	if WARN_STATUSES.has(status):
		return _warn_texture
	if STOP_STATUSES.has(status):
		return _stop_texture
	return null


## Number of pops in flight (tests).
func pop_count() -> int:
	return _pop_nodes.size()


## Advances the pops by [param delta] seconds (`_process`; tests call it).
func update_pops(delta: float) -> void:
	var i: int = 0
	while i < _pop_nodes.size():
		var node: Node3D = _pop_nodes[i]
		var t: float = _pop_t[i] + delta
		var k: float = clampf(t / POP_SECONDS, 0.0, 1.0)
		node.position = _pop_from[i] + Vector3(0.0, POP_RISE * k, 0.0)
		if k >= 1.0:
			node.free()
			_pop_nodes.remove_at(i)
			_pop_from.remove_at(i)
			_pop_t.remove_at(i)
			continue
		_pop_t[i] = t
		i += 1


## Drops every pop in flight.
func _clear_pops() -> void:
	for node: Node3D in _pop_nodes:
		node.free()
	_pop_nodes.clear()
	_pop_from.clear()
	_pop_t.clear()


## Reacts to one batch of sim events (SimDriver.ticks_advanced): rebuilds on
## structure changes, updates the status icon on `machine_status` and pops a
## crate on `machine_batch_done` of this map.
func handle_events(events: Array[SimEvent]) -> void:
	var structures_changed: bool = false
	for e: SimEvent in events:
		if e.type == &"structure_placed" or e.type == &"structure_removed":
			structures_changed = true
		elif not _on_map(e):
			continue
		elif e.type == MachineSystem.EVENT_STATUS:
			_statuses[e.entity] = StringName(DataRead.as_string(e.data.get("status")))
			_read_status(e.entity)
		elif e.type == MachineSystem.EVENT_BATCH_DONE:
			_spawn_pop(e)
	if structures_changed:
		rebuild()


func _place(s: PlacedStructure) -> Node3D:
	var model: String = MODELS.get(s.def_id, "")
	if model.is_empty() or not ModelLibrary.exists(model):
		return null
	var node: Node3D = ModelLibrary.instantiate(model)
	node.name = "machine_%d" % s.id
	# The model faces -Z, so at rotation 0 it turns 180 (as in DockView._place).
	node.rotation_degrees = Vector3(0.0, 180.0 - 90.0 * s.rotation, 0.0)
	node.position = Vector3(s.origin.x + s.size.x * 0.5, _ground(s.origin), s.origin.y + s.size.y * 0.5)
	add_child(node)
	return node


## The ground height under tile [param origin].
func _ground(origin: Vector2i) -> float:
	return PlaceholderTiles.top_height(_terrain.get_terrain(origin.x, origin.y)) if _terrain != null else 0.0


## Re-reads the status icon of structure [param id] (adds, swaps or hides it).
func _read_status(id: int) -> void:
	var old: Sprite3D = _icons.get(id, null)
	if old != null and is_instance_valid(old):
		old.free()
	_icons.erase(id)
	var texture: Texture2D = icon_texture_of(id)
	if texture == null:
		return
	var sprite: Sprite3D = Sprite3D.new()
	sprite.name = "status_icon"
	sprite.texture = texture
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	# A 64 px icon at pixel_size 0.008 reads about 0.5 m wide.
	sprite.pixel_size = 0.008
	sprite.no_depth_test = false
	var grid: WorldGrid = _world.map(map_id) if _world != null else null
	var placed: PlacedStructure = grid.structure(id) if grid != null else null
	var height: float = ICON_HEIGHTS.get(placed.def_id, ICON_HEIGHT) if placed != null else ICON_HEIGHT
	sprite.position = Vector3(0.0, height, 0.0)
	var model: Node3D = _models.get(id, null)
	if model == null:
		return
	model.add_child(sprite)
	_icons[id] = sprite


## Bobs the boards and spins the wheels of the machines whose status is WORKING.
func _animate_working(delta: float) -> void:
	for id: int in _models:
		if _statuses.get(id, &"") != MachineState.WORKING:
			continue
		var model: Node3D = _models[id]
		var board: Node3D = model.find_child("board", true, false) as Node3D
		if board != null:
			# Parts carry their own origin (lowpoly_kit): bob around the rest height.
			if not board.has_meta(&"rest_y"):
				board.set_meta(&"rest_y", board.position.y)
			var rest_y: float = board.get_meta(&"rest_y")
			board.position.y = rest_y + BOARD_BOB * sin(_clock * TAU * BOARD_HZ)
		var wheel: Node3D = model.find_child("wheel", true, false) as Node3D
		if wheel != null:
			# The wheel's origin is its axle; rotation is in radians.
			wheel.rotation.x = wrapf(wheel.rotation.x + deg_to_rad(WHEEL_SPIN) * delta, 0.0, TAU)


## Pops the first output item's crate above the machine of event [param e].
func _spawn_pop(e: SimEvent) -> void:
	if _pop_nodes.size() >= MAX_POPS:
		return
	var model: Node3D = _models.get(e.entity, null)
	if model == null:
		return
	var outputs: Array = e.data.get("outputs", [])
	if outputs.is_empty():
		return
	var item: StringName = DataRead.as_string_name(DataRead.as_dict(outputs[0]).get("item"))
	var crate: String = HeldItemModels.model_of(item, HeldItemModels.Carry.CRATE)
	if crate.is_empty() or not ModelLibrary.exists(crate):
		return
	var node: Node3D = ModelLibrary.instantiate(crate)
	node.scale = Vector3.ONE * HeldItemModels.CRATE_SCALE
	model.add_child(node)
	node.position = Vector3(0.0, 1.0, 0.0)
	_pop_nodes.append(node)
	_pop_from.append(node.position)
	_pop_t.append(0.0)


## True when event [param e] concerns this map.
func _on_map(e: SimEvent) -> bool:
	return StringName(DataRead.as_string(e.data.get("map"))) == map_id


func _on_ticks_advanced(_ticks: int, events: Array[SimEvent]) -> void:
	handle_events(events)
