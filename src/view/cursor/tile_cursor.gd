class_name TileCursor
extends Node3D
## Shows which tile the mouse is over (a hover frame) and, while a placement
## is active, a translucent ghost tinted green (valid) or red (invalid).
##
## Picking is a ray against the ground plane (IsoMath through
## IsoCamera.screen_to_ground). Validity comes from `validity_check`, a stub
## until M0-05's PlaceStructure validation exists.
##
## Until the M1 build menu exists, `build_menu` (B) toggles a demo ghost,
## `place_rotate` (R) turns it and `place_cancel` (Esc, right mouse) ends it.
## The build menu will call begin_placement() / end_placement() instead.

## Emitted when the hovered tile changes. `on_map` is false when the mouse
## is off the map or outside the window.
signal hover_changed(tile: Vector2i, on_map: bool)

## Ghost tint when the placement is valid (ART §3 UI "good").
const GOOD_COLOR: Color = Color("#5BAE6A")
## Ghost tint when the placement is invalid (ART §3 UI "bad").
const BAD_COLOR: Color = Color("#D9534F")
## Hover frame colour (ART §3 UI "paper").
const FRAME_COLOR: Color = Color("#FFF3DC")
## Footprint of the demo ghost that `build_menu` toggles.
const DEMO_FOOTPRINT: Vector2i = Vector2i(2, 3)
## Height of the ghost box in metres.
const GHOST_HEIGHT: float = 1.0
## Height of the ghost's footprint outline: just above the grass tops.
const OUTLINE_Y: float = 0.09

## Camera used for picking. Required.
var camera: IsoCamera = null
## Terrain used for bounds and tile heights. Required.
var terrain: TerrainSource = null
## `func(origin: Vector2i, size: Vector2i) -> bool`: can a footprint of `size`
## (already rotated) be placed with its min corner at `origin`? Unset means valid.
var validity_check: Callable = Callable()
## Picks at this screen position instead of the mouse when it's finite (for
## screenshots and tests). Vector2.INF means "follow the mouse".
var fixed_screen_pos: Vector2 = Vector2.INF

## Tile under the cursor. Only meaningful while `has_hover` is true.
var hover_tile: Vector2i = Vector2i.ZERO
## True while the cursor is over a tile on the map.
var has_hover: bool = false
## True while a placement ghost is shown.
var ghost_active: bool = false
## Footprint of the ghost before rotation.
var ghost_footprint: Vector2i = DEMO_FOOTPRINT
## Footprint `build_menu` (B) toggles until the M1 build menu exists. WorldView
## sets it to its demo definition's size.
var demo_footprint: Vector2i = DEMO_FOOTPRINT
## Quarter turns applied to the ghost, 0 to 3.
var ghost_rotation: int = 0
## Result of the last validity check.
var ghost_valid: bool = false

var _frame: MeshInstance3D = null
var _ghost: MeshInstance3D = null
var _ghost_mesh: BoxMesh = null
var _ghost_material: StandardMaterial3D = null
var _outline: MeshInstance3D = null
var _outline_material: StandardMaterial3D = null
var _outline_size: Vector2i = Vector2i.ZERO


func _ready() -> void:
	var frame_material: StandardMaterial3D = _overlay_material()
	frame_material.albedo_color = FRAME_COLOR
	_frame = _add_mesh_child("HoverFrame", _frame_mesh(Vector2.ONE, 0.09, 0.3), frame_material)

	# A lit, translucent box so its faces shade differently and it reads as a volume.
	_ghost_mesh = BoxMesh.new()
	_ghost_material = StandardMaterial3D.new()
	_ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_material.disable_receive_shadows = true
	_ghost = _add_mesh_child("Ghost", _ghost_mesh, _ghost_material)

	_outline_material = _overlay_material()
	_outline = _add_mesh_child("GhostOutline", null, _outline_material)


## Starts showing a ghost for a footprint (before rotation).
func begin_placement(footprint: Vector2i) -> void:
	ghost_footprint = footprint
	ghost_rotation = 0
	ghost_active = true
	_refresh()


## Hides the ghost.
func end_placement() -> void:
	ghost_active = false
	_refresh()


## Min corner of the ghost's footprint: the hovered tile sits at its centre
## (rounded toward the min corner for even sizes).
func ghost_origin() -> Vector2i:
	var size: Vector2i = IsoMath.rotated_footprint(ghost_footprint, ghost_rotation)
	return hover_tile - Vector2i(floori((size.x - 1) / 2.0), floori((size.y - 1) / 2.0))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("build_menu"):
		if ghost_active:
			end_placement()
		else:
			begin_placement(demo_footprint)
	elif ghost_active and event.is_action_pressed("place_rotate"):
		ghost_rotation = posmod(ghost_rotation + 1, 4)
		_refresh()
	elif ghost_active and event.is_action_pressed("place_cancel"):
		end_placement()
	else:
		return
	get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	_update_hover()
	_refresh()


func _update_hover() -> void:
	var on_map: bool = false
	var tile: Vector2i = hover_tile
	if camera != null and terrain != null:
		var screen_pos: Vector2 = fixed_screen_pos
		if not screen_pos.is_finite():
			screen_pos = _pointer_position()
		if get_viewport().get_visible_rect().has_point(screen_pos):
			var ground: Vector3 = camera.screen_to_ground(screen_pos)
			if ground.is_finite():
				tile = IsoMath.world_to_tile(ground)
				on_map = terrain.has_tile(tile.x, tile.y)
	if on_map != has_hover or tile != hover_tile:
		hover_tile = tile
		has_hover = on_map
		hover_changed.emit(hover_tile, has_hover)


## The mouse in this viewport's pixels. Inside a PixelViewport, the
## container converts the window position itself (exact for the unsnapped
## camera, which is what IsoCamera holds while this node picks).
func _pointer_position() -> Vector2:
	var pixel_view: PixelViewport = get_viewport().get_parent() as PixelViewport
	if pixel_view != null:
		return pixel_view.pointer_position()
	return get_viewport().get_mouse_position()


func _refresh() -> void:
	if _frame == null:
		return
	_frame.visible = has_hover
	if has_hover:
		var top: float = PlaceholderTiles.top_height(terrain.get_terrain(hover_tile.x, hover_tile.y))
		_frame.position = IsoMath.tile_center(hover_tile, maxf(top, 0.0) + 0.03)
	var show_ghost: bool = ghost_active and has_hover
	_ghost.visible = show_ghost
	_outline.visible = show_ghost
	if not show_ghost:
		return
	var size: Vector2i = IsoMath.rotated_footprint(ghost_footprint, ghost_rotation)
	var origin: Vector2i = ghost_origin()
	ghost_valid = _is_valid(origin, size)
	var tint: Color = GOOD_COLOR if ghost_valid else BAD_COLOR
	_ghost_material.albedo_color = Color(tint, 0.6)
	_outline_material.albedo_color = tint
	_ghost_mesh.size = Vector3(float(size.x) - 0.2, GHOST_HEIGHT, float(size.y) - 0.2)
	var centre: Vector2 = Vector2(origin) + Vector2(size) * 0.5
	_ghost.position = Vector3(centre.x, GHOST_HEIGHT * 0.5 + 0.02, centre.y)
	if size != _outline_size:
		_outline.mesh = _frame_mesh(Vector2(size), 0.12, 0.15)
		_outline_size = size
	_outline.position = Vector3(centre.x, OUTLINE_Y, centre.y)


func _is_valid(origin: Vector2i, size: Vector2i) -> bool:
	if not validity_check.is_valid():
		return true
	return validity_check.call(origin, size) == true


func _add_mesh_child(node_name: String, mesh: Mesh, material: Material) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	add_child(mi)
	return mi


## A flat frame of `size` metres centred on the origin at y = 0: a ring
## `line` wide plus a fill with `fill_alpha`. White; the material tints it.
func _frame_mesh(size: Vector2, line: float, fill_alpha: float) -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var h: Vector2 = size * 0.5
	var ring: Color = Color(1.0, 1.0, 1.0, 0.95)
	_flat_rect(st, Vector2(-h.x, -h.y), Vector2(h.x, -h.y + line), ring)
	_flat_rect(st, Vector2(-h.x, h.y - line), Vector2(h.x, h.y), ring)
	_flat_rect(st, Vector2(-h.x, -h.y + line), Vector2(-h.x + line, h.y - line), ring)
	_flat_rect(st, Vector2(h.x - line, -h.y + line), Vector2(h.x, h.y - line), ring)
	_flat_rect(st, Vector2(-h.x + line, -h.y + line), Vector2(h.x - line, h.y - line),
			Color(1.0, 1.0, 1.0, fill_alpha))
	return st.commit()


## Adds a flat, upward-facing rectangle from `a` to `b` (x, z) at y = 0.
func _flat_rect(st: SurfaceTool, a: Vector2, b: Vector2, color: Color) -> void:
	# Clockwise seen from above, which is front-facing in Godot.
	var corners: Array[Vector3] = [Vector3(a.x, 0.0, a.y), Vector3(b.x, 0.0, a.y),
			Vector3(b.x, 0.0, b.y), Vector3(a.x, 0.0, b.y)]
	for i: int in [0, 1, 2, 0, 2, 3]:
		st.set_color(color)
		st.add_vertex(corners[i])


## Unshaded, alpha-blended, tinted by `albedo_color` times the vertex colour.
func _overlay_material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.disable_receive_shadows = true
	return mat
