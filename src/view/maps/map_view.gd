class_name MapView
extends Node3D
## The root of everything one map shows (TECH §5 "maps in the view"): WorldView
## keeps one per map and only the active one in the scene tree, so only it
## renders and processes. The camera, the cursor and the outline pass are
## shared and stay on WorldView.
##
## Subclasses: [FarmMapView] (the open farm: terrain, sea, day/night rig) and
## [InteriorMapView] (a restaurant room). The sim never knows which one is
## shown: every map keeps ticking.

## The map shown.
var map_id: StringName = &""


## Builds (or rebuilds) the view from [param world]. Called once when the map
## is first shown and again when the world is replaced.
func build(_world: SimWorld) -> void:
	pass


## The terrain the cursor picks on.
func terrain_source() -> TerrainSource:
	return null


## Ground rectangle (world X, Z) the camera focus stays in.
func camera_bounds() -> Rect2:
	var src: TerrainSource = terrain_source()
	return Rect2(Vector2.ZERO, Vector2(src.get_size())) if src != null else Rect2()


## Where the camera looks the first time the map is shown: focus (X, Z), yaw
## step, ortho size.
func start_view(world: SimWorld) -> Array:
	var def: MapDef = world.content.map_def(map_id) if world != null else null
	var focus: Vector2 = Vector2(def.start_focus) + Vector2(0.5, 0.5) if def != null else Vector2.ZERO
	return [focus, 0, IsoCamera.DEFAULT_SIZE]


## Sets the lighting to game hour [param hour] (0-24).
func set_hour(_hour: float) -> void:
	pass


## Called every frame while shown, with the camera's current yaw (degrees).
func follow_camera(_yaw_deg: float) -> void:
	pass
