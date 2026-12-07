class_name MapSwitcher
extends RefCounted
## Which map WorldView shows (D4, GDD §7, TECH §5): one [MapView] per map,
## only the active one inside WorldView's tree, the camera's view remembered
## per map, and the last restaurant shown (for the `M` key: farm ↔ last
## restaurant). WorldView owns one and exposes it through show_map(),
## toggle_map() and active_map().
##
## Switching never touches the sim: every map keeps ticking whichever is shown.

## The map shown, or &"" before the first show.
var active: StringName = &""
## The last interior map shown (where `M` goes from the farm), or &"".
var last_restaurant: StringName = &""

var _host: Node3D = null
var _camera: IsoCamera = null
var _views: Dictionary[StringName, MapView] = {}
## Per map: [focus Vector2, yaw step, ortho size] when it was last left.
var _cameras: Dictionary[StringName, Array] = {}
var _world: SimWorld = null


## A switcher that puts map views under [param host] and moves [param camera].
func _init(host: Node3D, camera: IsoCamera) -> void:
	_host = host
	_camera = camera


## Registers an already built view (the farm's).
func add_view(map_view: MapView) -> void:
	_views[map_view.map_id] = map_view
	if map_view.is_inside_tree():
		active = map_view.map_id


## The view of [param map_id], or null when it was never built.
func view(map_id: StringName) -> MapView:
	return _views.get(map_id, null)


## Every view built so far (shown or not).
func views() -> Array[MapView]:
	var out: Array[MapView] = []
	out.assign(_views.values())
	return out


## Forgets the camera views and rebuilds the built views for a new
## [param world] (a loaded save, a scenario). Interior views of maps the world
## doesn't have are dropped; when the active one goes, the farm is shown.
func reset(world: SimWorld) -> void:
	_world = world
	_cameras.clear()
	for id: StringName in _views.keys():
		var v: MapView = _views[id]
		if v is InteriorMapView:
			if world == null or world.map(id) == null:
				if active == id:
					_detach(v)
					active = &""
				_views.erase(id)
				v.queue_free()
			else:
				v.build(world)
	if last_restaurant != &"" and (world == null or world.map(last_restaurant) == null):
		last_restaurant = &""


## Shows map [param map_id]: leaves the current one (remembering its camera),
## builds the new one on first use, restores its camera. Returns false (and
## changes nothing) when the world has no such map.
func show(map_id: StringName) -> bool:
	if map_id == active:
		return true
	var target: MapView = _views.get(map_id, null)
	if target == null:
		var grid: WorldGrid = _world.map(map_id) if _world != null else null
		if grid == null or grid.kind != WorldGrid.KIND_INTERIOR:
			return false
		target = InteriorMapView.new(map_id)
		_views[map_id] = target
		target.build(_world)
	var old: MapView = _views.get(active, null)
	if old != null:
		_cameras[active] = [Vector2(_camera.target_focus.x, _camera.target_focus.z), _camera.get_yaw_step(),
				_camera.target_size]
		_detach(old)
	_host.add_child(target)
	active = map_id
	if target is InteriorMapView:
		last_restaurant = map_id
	_camera.bounds = target.camera_bounds()
	var cam: Array = _cameras.get(map_id, target.start_view(_world))
	var focus: Vector2 = cam[0]
	var step: int = cam[1]
	var size: float = cam[2]
	_camera.snap_to(focus, step, size)
	return true


## The map `M` switches to: the last restaurant from the farm (the first
## restaurant when none was shown yet), the farm from a restaurant.
func toggle_target() -> StringName:
	if active != NewGame.FARM:
		return NewGame.FARM
	if last_restaurant != &"":
		return last_restaurant
	if _world != null:
		for id: StringName in _world.map_ids():
			if _world.map(id).kind == WorldGrid.KIND_INTERIOR:
				return id
	return &""


## Frees every view that isn't in the tree (WorldView is going away).
func dispose() -> void:
	for v: MapView in _views.values():
		if is_instance_valid(v) and not v.is_inside_tree():
			v.free()
	_views.clear()


func _detach(v: MapView) -> void:
	if v.get_parent() == _host:
		_host.remove_child(v)
