class_name WorldView
extends Node3D
## The 3D world as the player sees it: one map at a time (D4), the isometric
## camera, the tile cursor and the outline pass (ART §4).
##
## In the game it renders inside a PixelViewport (main.tscn, ART §4a); call
## set_pixel_mode(true) there for 1 px outlines and pixel texture detail. The
## active map's light rig follows the sim clock (`--time=HH:MM` picks the hour).
##
## Maps (M1-09): every map has a [MapView] root, and only the active one is in
## the tree (a [MapSwitcher] swaps them and remembers the camera per map). The
## farm's root is the `FarmMap` node of the scene (day/night rig, terrain,
## structure placeholders, characters, the sea); restaurant interiors get an
## [InteriorMapView] the first time they are shown. Every map keeps ticking
## whichever is shown. Switch with [method show_map], [method toggle_map] (the
## `map_switch` action, `M`: farm <-> last restaurant), or by clicking a
## building linked to an interior (the shack's facade, [method open_structure_at]).
## [signal map_changed] tells the UI (the map tab bar).
##
## Farm terrain comes from a TerrainSource: the farm map of SimDriver.world
## through WorldGridTerrainSource (M0-05), rebuilt when the world is replaced. A
## world without that map (bare test worlds) falls back to the StubTerrainSource.
## The placement ghost is green when PlaceStructureCommand.validate passes for
## DEMO_DEF on the active map (a dry run; nothing is placed), until the M1
## build menu exists.
##
## The camera starts at the scenario camera preset the Boot autoload picked
## (`--scenario=<name> [--camera=<preset>]`, M0-08; the preset's map is shown),
## else at the farm's start focus. Interim debug arguments (after `--`)
## override single fields:
## - `--cam-focus=X,Z`: ground point to look at (world metres = tiles).
## - `--cam-yaw-step=N`: rotation step 0 to 3.
## - `--cam-size=S`: ortho size (8 to 60).
## - `--cursor=center`: pick at the screen centre instead of the mouse.
## - `--cursor=none`: no hover frame (the default in `--shot` runs, so a
##   screenshot never depends on where the mouse is).
## - `--ghost`: show the demo placement ghost.
## - `--map-switch`: press `M` once after start (screenshots of the switch).

## Emitted after the view switched to another map.
signal map_changed(map_id: StringName)

## Where the camera starts when the map has no start_focus: Grandma's farmyard,
## with the coast and sea behind.
const START_FOCUS: Vector2 = Vector2(52.0, 122.0)
## The farm map (the outdoor one; restaurants are interiors).
const MAP_ID: StringName = NewGame.FARM
## Definition the demo ghost (B, --ghost) dry-runs until the M1 build menu.
const DEMO_DEF: StringName = &"round_tank"
## Edge length (m) of the sea plane and the open-sea floor around the map.
const SEA_SIZE: float = 4096.0

@onready var farm_view: FarmMapView = $FarmMap
@onready var terrain_view: TerrainView = $FarmMap/Terrain
@onready var camera: IsoCamera = $Camera
@onready var cursor: TileCursor = $Cursor
@onready var rig: TimeOfDayRig = $FarmMap/TimeOfDayRig
@onready var post_fx: ScreenPostFx = $ScreenPostFx
@onready var characters: CharacterView = $FarmMap/Characters

## The sea surface (water_sea), one plane at PlaceholderTiles.WATER_Y.
var sea: MeshInstance3D = null

var _source: TerrainSource = null
var _ocean_floor: MeshInstance3D = null
var _shown_minute: int = -1
var _shadow_for_size: float = -1.0
var _stub_cast: StubCharacterSource = null
## The character source the farm and restaurant views draw (a stub or the
## real [class PeopleCharacterSource]); unbound when the world changes.
var _character_source: CharacterSource = null
## True when [member _character_source] is a [class PeopleCharacterSource]
## (stubs bind themselves, people sources bind through
## [method _show_characters]).
var _people_source_active: bool = false
var _maps: MapSwitcher = null


func _ready() -> void:
	_maps = MapSwitcher.new(self, camera)
	_maps.add_view(farm_view)
	_build_sea()
	cursor.camera = camera
	cursor.validity_check = _can_place
	_show_world(SimDriver.world)
	SimDriver.world_changed.connect(_show_world)
	_apply_debug_args()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _maps != null:
		_maps.dispose()


## Shows the farm map of [param world], or the stub island when it has none,
## and rebuilds the restaurant views already built.
func _show_world(world: SimWorld) -> void:
	if world != null and world.map(MAP_ID) != null:
		set_terrain_source(WorldGridTerrainSource.new(world, MAP_ID))
	else:
		set_terrain_source(StubTerrainSource.new())
	var demo: PlaceableDef = world.content.placeable(DEMO_DEF) if world != null else null
	cursor.demo_footprint = demo.size if demo != null else TileCursor.DEMO_FOOTPRINT
	_maps.reset(world)
	if _maps.active == &"":
		show_map(MAP_ID)
	else:
		_after_switch()
	_show_characters(world)


## The map shown.
func active_map() -> StringName:
	return _maps.active


## The last restaurant shown (where `M` goes from the farm), or &"".
func last_restaurant() -> StringName:
	return _maps.last_restaurant


## The view root of [param map_id], or null when it was never shown.
func map_view(map_id: StringName) -> MapView:
	return _maps.view(map_id)


## Shows map [param map_id] (the farm or a restaurant interior). Returns false
## when the world has no such map. The sim is not touched.
func show_map(map_id: StringName) -> bool:
	var was: StringName = _maps.active
	if not _maps.show(map_id):
		return false
	if _maps.active != was:
		_after_switch()
		map_changed.emit(_maps.active)
	return true


## Switches farm <-> last restaurant (the `map_switch` action, `M`).
func toggle_map() -> bool:
	var target: StringName = _maps.toggle_target()
	return target != &"" and show_map(target)


## Opens the interior linked to the building on [param tile] of the active map
## (clicking the shack's facade). Returns false when there is none.
func open_structure_at(tile: Vector2i) -> bool:
	var world: SimWorld = SimDriver.world
	var grid: WorldGrid = world.map(_maps.active) if world != null else null
	if grid == null or not grid.in_bounds(tile.x, tile.y):
		return false
	var s: PlacedStructure = grid.structure(grid.occupant(WorldGrid.Layer.BUILDING, tile.x, tile.y))
	if s == null or s.interior_map_id.is_empty():
		return false
	return show_map(s.interior_map_id)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("map_switch"):
		toggle_map()
	elif event.is_action_pressed("place_primary") and not cursor.ghost_active and cursor.has_hover:
		if not open_structure_at(cursor.hover_tile):
			return
	else:
		return
	get_viewport().set_input_as_handled()


## Points the cursor, the camera bounds, the light and the characters at the
## map just shown.
func _after_switch() -> void:
	var view: MapView = _maps.view(_maps.active)
	if view == null:
		return
	if view.terrain_source() != null:
		cursor.terrain = view.terrain_source()
	camera.bounds = view.camera_bounds()
	var world: SimWorld = SimDriver.world
	if world != null:
		_shown_minute = world.clock.minute_of_day_whole()
	# Both rigs set the shared toon parameters (glow, rim): the shown one wins.
	view.set_hour(float(maxi(_shown_minute, 0)) / 60.0 if world != null else rig.hour)
	view.follow_camera(camera.yaw_deg)
	_share_characters()


## Shows the people of every map. Scenarios with a scripted cast (StubCasts:
## `beans`, `stress_customers`, `shack`) keep their StubCharacterSource as a
## view fixture until M1-10 brings real customers and deletes them; every other
## world draws the real staff and the Owner through a StaffCharacterSource and
## the guests through a CustomerCharacterSource, both held by a
## PeopleCharacterSource over the sim's StaffSystem and RestaurantSystem.
## Whichever it is, every map's CharacterView shares it (each draws the
## characters on its own map).
func _show_characters(world: SimWorld) -> void:
	if _stub_cast != null:
		_stub_cast.unbind_driver()
	_stub_cast = StubCasts.source_for(_boot_scenario_name(), MAP_ID)
	var people: PeopleCharacterSource = null
	if _stub_cast != null:
		_stub_cast.unbind_driver()
	_stub_cast = StubCasts.source_for(_boot_scenario_name(), MAP_ID)
	if _people_source_active:
		people = _character_source as PeopleCharacterSource
		if people != null:
			people.unbind_driver()
		_people_source_active = false
	if _stub_cast != null:
		_stub_cast.bind_driver()
		_character_source = _stub_cast
	elif world != null:
		people = _character_source as PeopleCharacterSource
		if people == null:
			people = PeopleCharacterSource.new()
		people.bind_driver()
		people.refresh(world)
		_character_source = people
		_people_source_active = true
	else:
		_character_source = null
	characters.map_id = MAP_ID
	characters.content = world.content if world != null else null
	characters.ground_height = _ground_height
	characters.set_source(_character_source)
	_share_characters()
	_show_stub_props()


## Gives the restaurant views built so far the shared character source.
func _share_characters() -> void:
	if _maps == null:
		return
	for view: MapView in _maps.views():
		var interior: InteriorMapView = view as InteriorMapView
		if interior != null and interior.characters != null and interior.characters.source() != _character_source:
			interior.characters.set_source(_character_source)


## Places the stub cast's farm scenery (stools, crates) under a StubProps node
## of the farm view. Goes away with the stub casts.
func _show_stub_props() -> void:
	var old: Node = farm_view.get_node_or_null(^"StubProps")
	if old != null:
		old.free()
	if _stub_cast == null or _stub_cast.props.is_empty():
		return
	var root: Node3D = Node3D.new()
	root.name = "StubProps"
	farm_view.add_child(root)
	for prop: Dictionary in _stub_cast.props:
		var model: String = DataRead.as_string(prop["model"])
		if not ModelLibrary.exists(model):
			continue
		var pos: Vector2 = prop["pos"]
		var n: Node3D = ModelLibrary.instantiate(model)
		n.position = Vector3(pos.x, _ground_height(pos) + DataRead.as_float(prop["y"]), pos.y)
		n.rotation_degrees = Vector3(0.0, DataRead.as_float(prop["yaw"]), 0.0)
		root.add_child(n)


## Height of the ground (m) under tile-space position [param pos] of the farm.
func _ground_height(pos: Vector2) -> float:
	if _source == null:
		return 0.0
	var x: int = floori(pos.x)
	var y: int = floori(pos.y)
	if not _source.has_tile(x, y):
		return 0.0
	return PlaceholderTiles.top_height(_source.get_terrain(x, y))


## Shows a different farm terrain source (M0-05: an adapter over WorldGrid).
func set_terrain_source(source: TerrainSource) -> void:
	_source = source
	farm_view.source = source
	terrain_view.set_source(source)
	var map_size: Vector2 = Vector2(source.get_size())
	if _maps == null or _maps.active == MAP_ID:
		cursor.terrain = source
		camera.bounds = Rect2(Vector2.ZERO, map_size)
	var centre: Vector3 = Vector3(map_size.x * 0.5, 0.0, map_size.y * 0.5)
	sea.position = centre + Vector3(0.0, PlaceholderTiles.WATER_Y, 0.0)
	_ocean_floor.position = centre


## Ghost validity: a dry run of PlaceStructureCommand for DEMO_DEF at the ghost's
## origin and rotation on the active map (terrain, layers, ownership and
## cost). Worlds without the map use the stub rule.
func _can_place(origin: Vector2i, size: Vector2i) -> bool:
	var world: SimWorld = SimDriver.world
	var map_id: StringName = _maps.active if _maps != null else MAP_ID
	if world == null or world.map(map_id) == null:
		return _stub_can_place(origin, size)
	var dry_run: PlaceStructureCommand = PlaceStructureCommand.new(map_id, DEMO_DEF, origin, cursor.ghost_rotation)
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


## Places the camera at the start view: the farm's start focus, or the
## scenario camera preset the Boot autoload picked (`--scenario`, `--camera`),
## showing the preset's map first. The interim `--cam-*` arguments override
## single fields of either.
func _apply_debug_args() -> void:
	var start: Vector2 = START_FOCUS
	var step: int = 0
	var ortho: float = IsoCamera.DEFAULT_SIZE
	var map_def: MapDef = SimDriver.world.content.map_def(MAP_ID) if SimDriver.world != null else null
	if map_def != null:
		start = Vector2(map_def.start_focus) + Vector2(0.5, 0.5)
	var preset: ScenarioCamera = _boot_camera()
	if preset != null:
		if preset.map_id != _maps.active and not show_map(preset.map_id):
			push_warning("WorldView: camera preset '%s' shows map '%s', which the world doesn't have"
					% [preset.name, preset.map_id])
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
	if UserArgs.has_flag("map-switch"):
		toggle_map.call_deferred()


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
	var view: MapView = _maps.view(_maps.active)
	if view != null:
		view.follow_camera(camera.yaw_deg)
	_fit_shadows()


## Sets the shown map's light rig to the sim clock, once per game minute.
func _follow_clock() -> void:
	var world: SimWorld = SimDriver.world
	if world == null:
		return
	var minute: int = world.clock.minute_of_day_whole()
	if minute == _shown_minute:
		return
	_shown_minute = minute
	var view: MapView = _maps.view(_maps.active)
	if view != null:
		view.set_hour(float(minute) / 60.0)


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
	farm_view.add_child(sea)
	_ocean_floor = MeshInstance3D.new()
	_ocean_floor.name = "OceanFloor"
	_ocean_floor.mesh = ToonTiles.build_ocean_floor(SEA_SIZE)
	_ocean_floor.material_override = ToonTiles.material()
	_ocean_floor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	farm_view.add_child(_ocean_floor)


func _center_cursor() -> void:
	cursor.fixed_screen_pos = get_viewport().get_visible_rect().size * 0.5
