class_name TanksView
extends Node3D
## Every fish tank of one map (TECH §5 `TankView`, ART §7): a [TankView] per
## placed container plus one shared [TankFx] for splashes, bubbles and sparkles.
##
## It listens, it does not poll: the tank list is rebuilt when the world is
## replaced or a structure is placed or removed; a livestock event (`fed`,
## `harvested`, `stocked`, `fish_lost`, `water_changed`, `stress_warning`)
## re-reads that one tank and plays its effect; the slow drifts that push no
## event (growth, stress, murk) are picked up by a round-robin that re-reads
## [constant REFRESH_PER_BATCH] tanks per batch of sim ticks. The drawn values
## follow smoothly, so a late read never pops.
##
## Per frame, every tank gets a cheap update (smoothing, timers), and the boids
## run under a fish budget: schools take turns, each simulating the time it
## waited, so 30 tanks of 20 fish cost about the same as [constant FISH_BUDGET]
## fish. Tanks off screen skip their effects and their boids.
##
##     var tanks: TanksView = TanksView.new()
##     tanks.map_id = &"farm"
##     world_view.add_child(tanks)      # follows SimDriver by itself
##
## Debug (screenshots): `--tank-fx=fed|harvested|stocked|water_changed` replays
## that event on every tank of the map once, `--tank-fx-at=<s>` seconds (default
## 1.5) after the view started. The sim's own events fire while a scenario is
## set up, before any view exists, so a shot would never show them otherwise.
## `--no-tanks` draws no tanks at all (a bench baseline: see tools/bench.ps1).

## Tanks re-read per batch of sim ticks (every tank about every 2 s at 1×
## with 30 tanks and one batch per frame at 60 fps, more often with fewer).
const REFRESH_PER_BATCH: int = 2
## Fish moved per frame at most (the boids budget). Schools that miss a frame
## catch up on their next turn.
const FISH_BUDGET: int = 360
## Events this view reacts to.
const TANK_EVENTS: Array[StringName] = [
	LivestockSystem.EVENT_FED, LivestockSystem.EVENT_HARVESTED, LivestockSystem.EVENT_STOCKED,
	LivestockSystem.EVENT_FISH_LOST, LivestockSystem.EVENT_WATER_CHANGED,
	LivestockSystem.EVENT_STRESS_WARNING, LivestockSystem.EVENT_SICK,
]

## The map drawn.
@export var map_id: StringName = &"farm"
## The shared effects node.
var fx: TankFx = null
## Camera used for culling (null: the viewport's current camera; tests set it
## or leave every tank on screen when there is none).
var camera: Camera3D = null

var _world: SimWorld = null
var _views: Dictionary[int, TankView] = {}
var _order: Array[int] = []
var _refresh_cursor: int = 0
var _school_cursor: int = 0
var _on_screen: Dictionary[int, bool] = {}
var _debug_fx: StringName = &""
var _debug_fx_at: float = 1.5
var _clock: float = 0.0


func _ready() -> void:
	fx = TankFx.new()
	fx.name = "Fx"
	add_child(fx)
	if UserArgs.has_flag("no-tanks"):
		visible = false
		process_mode = Node.PROCESS_MODE_DISABLED
		return
	SimDriver.world_changed.connect(show_world)
	SimDriver.ticks_advanced.connect(_on_ticks_advanced)
	_debug_fx = StringName(UserArgs.get_value("tank-fx"))
	var at_text: String = UserArgs.get_value("tank-fx-at")
	if at_text.is_valid_float():
		_debug_fx_at = at_text.to_float()
	show_world(SimDriver.world)


func _process(delta: float) -> void:
	update_views(minf(delta, 0.1))


## Draws the tanks of [param world]'s map (none when it has no such map).
func show_world(world: SimWorld) -> void:
	_world = world
	rebuild()


## Rebuilds every tank view from the grid and reads each tank's state.
func rebuild() -> void:
	for id: int in _views:
		_views[id].free()
	_views.clear()
	_order.clear()
	_on_screen.clear()
	if fx != null:
		fx.clear()
	var grid: WorldGrid = _world.map(map_id) if _world != null else null
	if grid == null:
		return
	var terrain: WorldGridTerrainSource = WorldGridTerrainSource.new(_world, map_id)
	for s: PlacedStructure in grid.structures():
		if not TankView.has_model(s.def_id):
			continue
		var view: TankView = TankView.create(s.id, s.def_id, s.rotation, fx, hash(s.id) ^ _world.world_seed)
		var base: float = PlaceholderTiles.top_height(terrain.get_terrain(s.origin.x, s.origin.y))
		view.position = Vector3(s.origin.x + s.size.x * 0.5, base, s.origin.y + s.size.y * 0.5)
		add_child(view)
		_views[s.id] = view
		_order.append(s.id)
		_read(s.id)
		view.snap_to_targets()
		# Pre-warm so a fresh view (load, screenshot) shows a swimming school.
		for i: int in 30:
			view.pending_dt = 1.0 / 30.0
			view.step_school()


## Number of tank views (tests).
func tank_count() -> int:
	return _views.size()


## The view of tank [param id], or null.
func tank_view(id: int) -> TankView:
	return _views.get(id, null)


## Per-frame update of every tank by [param delta] seconds: smoothing and
## effects for all, boids for on-screen schools under [constant FISH_BUDGET].
## Called from `_process`; tests call it directly.
func update_views(delta: float) -> void:
	_clock += delta
	if _debug_fx != &"" and _clock >= _debug_fx_at:
		_replay_debug_fx()
	if fx != null:
		fx.advance(delta)
	if _order.is_empty():
		return
	var planes: Array[Plane] = _frustum()
	for id: int in _order:
		var view: TankView = _views[id]
		var visible_now: bool = _in_frustum(planes, view.global_position + Vector3(0.0, 0.6, 0.0), view.cull_radius)
		_on_screen[id] = visible_now
		view.school.visible = visible_now
		view.update_view(delta, visible_now)
	var spent: int = 0
	var n: int = _order.size()
	for k: int in n:
		var id: int = _order[(_school_cursor + k) % n]
		var view: TankView = _views[id]
		if not _on_screen[id] or view.school_cost() == 0:
			continue
		if spent > 0 and spent + view.school_cost() > FISH_BUDGET:
			_school_cursor = (_school_cursor + k) % n
			return
		view.step_school()
		spent += view.school_cost()
	_school_cursor = 0


## True when tank [param id] was inside the camera's view last frame.
func is_on_screen(id: int) -> bool:
	return _on_screen.get(id, false)


func _on_ticks_advanced(_ticks: int, events: Array[SimEvent]) -> void:
	handle_events(events)


## Reacts to one batch of sim events (SimDriver.ticks_advanced): rebuilds on
## structure changes, re-reads and animates the tanks named by livestock
## events, then re-reads the next tanks of the round-robin.
func handle_events(events: Array[SimEvent]) -> void:
	var structures_changed: bool = false
	for e: SimEvent in events:
		if e.type == &"structure_placed" or e.type == &"structure_removed":
			structures_changed = true
		elif TANK_EVENTS.has(e.type) and _views.has(e.entity):
			_read(e.entity)
			_views[e.entity].on_event(e.type, e.data)
	if structures_changed:
		rebuild()
		return
	_refresh_some()


## Re-reads the next [constant REFRESH_PER_BATCH] tanks (round-robin).
func _refresh_some() -> void:
	var n: int = _order.size()
	for k: int in mini(REFRESH_PER_BATCH, n):
		_refresh_cursor = (_refresh_cursor + 1) % n
		_read(_order[_refresh_cursor])


func _read(id: int) -> void:
	if _world == null:
		return
	var ls: LivestockSystem = LivestockSystem.of(_world)
	if ls == null:
		return
	var t: TankState = ls.tank(id)
	if t == null:
		t = ls.peek_tank(_world, map_id, id)
	_views[id].show_state(t, _world.content)


## Plays the `--tank-fx` event on every tank once.
func _replay_debug_fx() -> void:
	for id: int in _order:
		_views[id].on_event(_debug_fx, {"fish": _views[id].school.count})
	_debug_fx = &""


func _frustum() -> Array[Plane]:
	var cam: Camera3D = camera
	if cam == null and is_inside_tree():
		cam = get_viewport().get_camera_3d()
	var planes: Array[Plane] = []
	if cam != null and cam.is_inside_tree():
		planes.assign(cam.get_frustum())
	return planes


static func _in_frustum(planes: Array[Plane], center: Vector3, radius: float) -> bool:
	for p: Plane in planes:
		if p.distance_to(center) > radius:
			return false
	return true
