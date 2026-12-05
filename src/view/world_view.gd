class_name WorldView
extends Node3D
## The 3D world as the player sees it: terrain, the isometric camera, the tile
## cursor, and a placeholder light rig and ocean (M0-09 replaces the look).
##
## Terrain comes from a TerrainSource. Until M0-05 lands it's the generated
## StubTerrainSource; afterwards call set_terrain_source() with an adapter over
## WorldGrid.
##
## Interim debug arguments (after `--`), until M0-08/M0-10 add scenario camera
## presets:
## - `--cam-focus=X,Z`: ground point to look at (world metres = tiles).
## - `--cam-yaw-step=N`: rotation step 0 to 3.
## - `--cam-size=S`: ortho size (8 to 60).
## - `--cursor=center`: pick at the screen centre instead of the mouse.
## - `--ghost`: show the demo placement ghost.

## Where the camera starts: Grandma's farmyard, with the coast and sea behind.
const START_FOCUS: Vector2 = Vector2(52.0, 122.0)

@onready var terrain_view: TerrainView = $Terrain
@onready var camera: IsoCamera = $Camera
@onready var cursor: TileCursor = $Cursor
@onready var ocean: MeshInstance3D = $Ocean

var _source: TerrainSource = null


func _ready() -> void:
	cursor.camera = camera
	cursor.validity_check = _stub_can_place
	set_terrain_source(StubTerrainSource.new())
	_apply_debug_args()


## Shows a different terrain source (M0-05: an adapter over WorldGrid).
func set_terrain_source(source: TerrainSource) -> void:
	_source = source
	terrain_view.set_source(source)
	cursor.terrain = source
	var map_size: Vector2 = Vector2(source.get_size())
	camera.bounds = Rect2(Vector2.ZERO, map_size)
	ocean.position = Vector3(map_size.x * 0.5, PlaceholderTiles.WATER_Y - 0.02, map_size.y * 0.5)


## Stub placement rule until M0-05's PlaceStructure validation: every tile of
## the footprint must be on the map and be dry, open ground (sand or land).
func _stub_can_place(origin: Vector2i, size: Vector2i) -> bool:
	for y: int in range(origin.y, origin.y + size.y):
		for x: int in range(origin.x, origin.x + size.x):
			if not _source.has_tile(x, y):
				return false
			var kind: int = _source.get_terrain(x, y)
			if kind != TerrainSource.Kind.LAND and kind != TerrainSource.Kind.SAND:
				return false
	return true


## Places the camera at the start view, or where the debug arguments say.
func _apply_debug_args() -> void:
	var focus_xz: Vector2 = UserArgs.parse_vector2(UserArgs.get_value("cam-focus"), START_FOCUS)
	var step: int = UserArgs.get_int("cam-yaw-step", 0)
	var ortho: float = IsoCamera.DEFAULT_SIZE
	var size_text: String = UserArgs.get_value("cam-size")
	if size_text.is_valid_float():
		ortho = size_text.to_float()
	camera.snap_to(focus_xz, step, ortho)
	if UserArgs.get_value("cursor") == "center":
		cursor.fixed_screen_pos = get_viewport().get_visible_rect().size * 0.5
	if UserArgs.has_flag("ghost"):
		cursor.begin_placement(TileCursor.DEMO_FOOTPRINT)
