class_name WorldView
extends Node3D
## The 3D world as the player sees it: terrain, the sea, the isometric camera,
## the tile cursor, the time-of-day light rig and the outline pass (ART §4).
##
## In the game it renders inside a PixelViewport (main.tscn, ART §4a); call
## set_pixel_mode(true) there for 1 px outlines and pixel texture detail. The
## light rig follows the sim clock (`--time=HH:MM` picks the hour).
##
## Terrain comes from a TerrainSource: the farm map of SimDriver.world through
## WorldGridTerrainSource (M0-05), rebuilt when the world is replaced. A world
## without that map (bare test worlds) falls back to the StubTerrainSource.
## The placement ghost is green when PlaceStructureCommand.validate passes for
## DEMO_DEF (a dry run; nothing is placed), until the M1 build menu exists.
##
## The camera starts at the scenario camera preset the Boot autoload picked
## (`--scenario=<name> [--camera=<preset>]`, M0-08), else at the map's start
## focus. Interim debug arguments (after `--`) override single fields:
## - `--cam-focus=X,Z`: ground point to look at (world metres = tiles).
## - `--cam-yaw-step=N`: rotation step 0 to 3.
## - `--cam-size=S`: ortho size (8 to 60).
## - `--cursor=center`: pick at the screen centre instead of the mouse.
## - `--cursor=none`: no hover frame (the default in `--shot` runs, so a
##   screenshot never depends on where the mouse is).
## - `--ghost`: show the demo placement ghost.

## Where the camera starts when the map has no start_focus: Grandma's farmyard,
## with the coast and sea behind.
const START_FOCUS: Vector2 = Vector2(52.0, 122.0)
## The map shown (map switching comes with M1-09).
const MAP_ID: StringName = &"farm"
## Definition the demo ghost (B, --ghost) dry-runs until the M1 build menu.
const DEMO_DEF: StringName = &"round_tank"
## Edge length (m) of the sea plane and the open-sea floor around the map.
const SEA_SIZE: float = 4096.0

@onready var terrain_view: TerrainView = $Terrain
@onready var camera: IsoCamera = $Camera
@onready var cursor: TileCursor = $Cursor
@onready var rig: TimeOfDayRig = $TimeOfDayRig
@onready var post_fx: ScreenPostFx = $ScreenPostFx
@onready var characters: CharacterView = $Characters

## The sea surface (water_sea), one plane at PlaceholderTiles.WATER_Y.
var sea: MeshInstance3D = null

var _source: TerrainSource = null
var _ocean_floor: MeshInstance3D = null
var _shown_minute: int = -1
var _shadow_for_size: float = -1.0
var _stub_cast: StubCharacterSource = null


func _ready() -> void:
	_build_sea()
	cursor.camera = camera
	cursor.validity_check = _can_place
	_show_world(SimDriver.world)
	SimDriver.world_changed.connect(_show_world)
	_apply_debug_args()


## Shows the farm map of [param world], or the stub island when it has none.
func _show_world(world: SimWorld) -> void:
	if world != null and world.map(MAP_ID) != null:
		set_terrain_source(WorldGridTerrainSource.new(world, MAP_ID))
	else:
		set_terrain_source(StubTerrainSource.new())
	var demo: PlaceableDef = world.content.placeable(DEMO_DEF) if world != null else null
	cursor.demo_footprint = demo.size if demo != null else TileCursor.DEMO_FOOTPRINT
	_show_characters(world)



## Shows the people of [param world]'s map. Until M1-06 and M1-10 the sim has
## none, so scenarios with a scripted cast (StubCasts: `beans`,
## `stress_customers`) get a StubCharacterSource; M1-06 replaces this with a
## source over the sim's staff and customers.
func _show_characters(world: SimWorld) -> void:
	if _stub_cast != null:
		_stub_cast.unbind_driver()
	_stub_cast = StubCasts.source_for(_boot_scenario_name(), MAP_ID)
	if _stub_cast != null:
		_stub_cast.bind_driver()
	characters.map_id = MAP_ID
	characters.content = world.content if world != null else null
	characters.ground_height = _ground_height
	characters.set_source(_stub_cast)
	_show_stub_props()



## Places the stub cast's scenery (stools, crates) under a StubProps node.
## Goes away with the stub casts.
func _show_stub_props() -> void:
	var old: Node = get_node_or_null(^"StubProps")
	if old != null:
		old.free()
	if _stub_cast == null or _stub_cast.props.is_empty():
		return
	var root: Node3D = Node3D.new()
	root.name = "StubProps"
	add_child(root)
	for prop: Dictionary in _stub_cast.props:
		var model: String = DataRead.as_string(prop["model"])
		if not ModelLibrary.exists(model):
			continue
		var pos: Vector2 = prop["pos"]
		var n: Node3D = ModelLibrary.instantiate(model)
		n.position = Vector3(pos.x, _ground_height(pos) + DataRead.as_float(prop["y"]), pos.y)
		n.rotation_degrees = Vector3(0.0, DataRead.as_float(prop["yaw"]), 0.0)
		root.add_child(n)

## Height of the ground (m) under tile-space position [param pos] of the shown map.
func _ground_height(pos: Vector2) -> float:
	if _source == null:
		return 0.0
	var x: int = floori(pos.x)
	var y: int = floori(pos.y)
	if not _source.has_tile(x, y):
		return 0.0
	return PlaceholderTiles.top_height(_source.get_terrain(x, y))

## Shows a different terrain source (M0-05: an adapter over WorldGrid).
func set_terrain_source(source: TerrainSource) -> void:
	_source = source
	terrain_view.set_source(source)
	cursor.terrain = source
	var map_size: Vector2 = Vector2(source.get_size())
	camera.bounds = Rect2(Vector2.ZERO, map_size)
	var centre: Vector3 = Vector3(map_size.x * 0.5, 0.0, map_size.y * 0.5)
	sea.position = centre + Vector3(0.0, PlaceholderTiles.WATER_Y, 0.0)
	_ocean_floor.position = centre


## Ghost validity: a dry run of PlaceStructureCommand for DEMO_DEF at the ghost's
## origin and rotation (terrain, layers, ownership and cost). Worlds without the
## map use the stub rule.
func _can_place(origin: Vector2i, size: Vector2i) -> bool:
	var world: SimWorld = SimDriver.world
	if world == null or world.map(MAP_ID) == null:
		return _stub_can_place(origin, size)
	var dry_run: PlaceStructureCommand = PlaceStructureCommand.new(MAP_ID, DEMO_DEF, origin, cursor.ghost_rotation)
	return dry_run.validate(world).is_empty()


## Stub placement rule for worlds without a farm map: every tile of the
## footprint must be on the map and be dry, open ground (sand or land).
func _stub_can_place(origin: Vector2i, size: Vector2i) -> bool:
	for y: int in range(origin.y, origin.y + size.y):
		for x: int in range(origin.x, origin.x + size.x):
			if not _source.has_tile(x, y):
				return false
			var kind: int = _source.get_terrain(x, y)
			if kind != TerrainSource.Kind.LAND and kind != TerrainSource.Kind.SAND:
				return false
	return true


## Places the camera at the start view: the map's start focus, or the
## scenario camera preset the Boot autoload picked (`--scenario`, `--camera`).
## The interim `--cam-*` arguments override single fields of either.
func _apply_debug_args() -> void:
	var start: Vector2 = START_FOCUS
	var step: int = 0
	var ortho: float = IsoCamera.DEFAULT_SIZE
	var map_def: MapDef = SimDriver.world.content.map_def(MAP_ID) if SimDriver.world != null else null
	if map_def != null:
		start = Vector2(map_def.start_focus) + Vector2(0.5, 0.5)
	var preset: ScenarioCamera = _boot_camera()
	if preset != null:
		if preset.map_id != MAP_ID:
			push_warning("WorldView: camera preset '%s' shows map '%s'; only '%s' can be shown until M1-09"
					% [preset.name, preset.map_id, MAP_ID])
		start = preset.focus
		step = preset.yaw_step
		ortho = preset.size
	var focus_xz: Vector2 = UserArgs.parse_vector2(UserArgs.get_value("cam-focus"), start)
	step = UserArgs.get_int("cam-yaw-step", step)
	var size_text: String = UserArgs.get_value("cam-size")
	if size_text.is_valid_float():
		ortho = size_text.to_float()
	camera.snap_to(focus_xz, step, ortho)
	var cursor_mode: String = UserArgs.get_value("cursor", "none" if UserArgs.has_flag("shot") else "")
	if cursor_mode == "none":
		# Screenshots must not depend on where the mouse happens to be.
		cursor.visible = false
		cursor.process_mode = Node.PROCESS_MODE_DISABLED
	elif cursor_mode == "center":
		# Deferred: a PixelViewport parent sizes our viewport after this _ready.
		_center_cursor.call_deferred()
	if UserArgs.has_flag("ghost"):
		cursor.begin_placement(cursor.demo_footprint)


## The camera preset picked by the Boot autoload, or null (no scenario, or no
## Boot node, as in tests that build this scene on their own).
func _boot_camera() -> ScenarioCamera:
	var boot: Node = get_node_or_null(^"/root/Boot")
	if boot == null:
		return null
	var preset: Object = boot.get(&"camera")
	return preset as ScenarioCamera


## Name of the scenario the Boot autoload loaded, or "" (none, or no Boot node).
func _boot_scenario_name() -> String:
	var boot: Node = get_node_or_null(^"/root/Boot")
	if boot == null:
		return ""
	var loaded_obj: Object = boot.get(&"scenario")
	var loaded: Scenario = loaded_obj as Scenario
	return loaded.name if loaded != null else ""


## Pixel-art rendering on or off (ART §4a): 1 px outlines, pixel texture
## detail and dithered toon bands on the shared materials. Call it when this
## view renders inside a PixelViewport (main.gd does).
func set_pixel_mode(on: bool) -> void:
	post_fx.pixel_mode = on
	PixelDetail.enable(on)


func _process(_delta: float) -> void:
	_follow_clock()
	_fit_shadows()


## Sets the light rig's hour from the sim clock, once per game minute.
func _follow_clock() -> void:
	var world: SimWorld = SimDriver.world
	if world == null:
		return
	var minute: int = world.clock.minute_of_day_whole()
	if minute == _shown_minute:
		return
	_shown_minute = minute
	rig.hour = float(minute) / 60.0


## Keeps the whole visible ground inside the sun's shadow range. The camera
## sits IsoCamera.DISTANCE back along its view axis, and the visible ground
## reaches about one ortho size nearer and farther than the focus.
func _fit_shadows() -> void:
	var cam_size: float = snappedf(camera.size, 1.0)
	if cam_size == _shadow_for_size or rig.sun == null:
		return
	_shadow_for_size = cam_size
	rig.sun.directional_shadow_max_distance = IsoCamera.DISTANCE + cam_size * 1.2
	rig.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS


## Builds the sea surface (water_sea, which colours itself by the depth to
## the seabed blocks below) and the open-sea floor past the map edge.
func _build_sea() -> void:
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(SEA_SIZE, SEA_SIZE)
	sea = MeshInstance3D.new()
	sea.name = "Sea"
	sea.mesh = plane
	sea.material_override = ToonMaterials.get_material(ToonMaterials.WATER_SEA)
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)
	_ocean_floor = MeshInstance3D.new()
	_ocean_floor.name = "OceanFloor"
	_ocean_floor.mesh = ToonTiles.build_ocean_floor(SEA_SIZE)
	_ocean_floor.material_override = ToonTiles.material()
	_ocean_floor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ocean_floor)


func _center_cursor() -> void:
	cursor.fixed_screen_pos = get_viewport().get_visible_rect().size * 0.5
