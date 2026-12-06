class_name PixelViewport
extends SubViewportContainer
## Renders the 3D world as crisp pixel art (ART §4a, D2 amended at G1).
##
## The 3D scene lives inside this container's SubViewport, which renders at
## the window size divided by `pixel_scale`. The container scales it back up
## with nearest-neighbour filtering. UI belongs *outside* (a CanvasLayer or a
## Control sibling), so it stays at full resolution.
##
## Scene layout:
##
##     Main (any Node)
##     ├── PixelViewport          <- this script, any position in the tree
##     │   └── SubViewport        <- created if missing
##     │       └── WorldView      <- every 3D node, including the Camera3D
##     └── UI (CanvasLayer)       <- full resolution
##
## Every frame, after the cameras have moved (process_priority is high), it
## snaps the SubViewport's orthographic camera onto the texel grid and shifts
## the upscaled image by the sub-pixel remainder (PixelSnap): static objects
## never shimmer and panning stays smooth. Cameras keep writing their own
## unsnapped transform each frame (IsoCamera does); a camera that is placed
## once is also fine.
##
## Input reaches the 3D scene through the container, already converted to
## internal pixels, so IsoCamera picking (`screen_to_ground`) and TileCursor
## work unchanged. Use `screen_to_internal()` / `internal_to_screen()` to place
## full-resolution UI over 3D things.
##
## The internal resolution has `margin_px` extra pixels on every side so the
## shifted image never shows an edge.

## Emitted when the internal resolution changes (window resize or new scale).
signal internal_size_changed(size_px: Vector2i)

## Screen pixels per internal pixel. ART §4a candidates at 1080p: 2 (960 × 540),
## 3 (640 × 360) and 4 (480 × 270). 1 renders at full resolution.
@export_range(1, 8) var pixel_scale: int = 3:
	set(value):
		pixel_scale = clampi(value, 1, 8)
		if is_node_ready():
			_layout()
## Snap the camera to the texel grid (and offset the image by the remainder).
@export var snap_camera: bool = true
## Extra internal pixels rendered around the visible area.
@export_range(1, 4) var margin_px: int = 2:
	set(value):
		margin_px = clampi(value, 1, 4)
		if is_node_ready():
			_layout()

## The SubViewport the 3D world renders into.
var sub_viewport: SubViewport

var _camera: Camera3D = null
var _unsnapped: Transform3D = Transform3D.IDENTITY
var _last_written: Transform3D = Transform3D.IDENTITY
var _offset: Vector2 = Vector2.ZERO
var _internal: Vector2i = Vector2i.ZERO


func _init() -> void:
	# After every camera's _process (lower priorities run first).
	process_priority = 10000


func _ready() -> void:
	stretch = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	sub_viewport = _find_or_make_sub_viewport()
	sub_viewport.msaa_3d = Viewport.MSAA_DISABLED
	sub_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	sub_viewport.use_taa = false
	sub_viewport.use_debanding = false
	sub_viewport.scaling_3d_scale = 1.0
	sub_viewport.audio_listener_enable_3d = true
	sub_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_viewport().size_changed.connect(_layout)
	_layout()


## Moves `node` (with its children) into the SubViewport. For wiring a 3D
## scene in from code; scenes can also put their 3D nodes there directly.
func adopt(node: Node) -> void:
	if node.get_parent() != null:
		node.reparent(sub_viewport, false)
	else:
		sub_viewport.add_child(node)


## The internal resolution in pixels, margins included.
func internal_size() -> Vector2i:
	return _internal


## Converts a window position (pixels) to a position in the SubViewport.
func screen_to_internal(screen_pos: Vector2) -> Vector2:
	return (screen_pos - position) / float(pixel_scale)


## Converts a SubViewport position (for example Camera3D.unproject_position)
## to a window position, for full-resolution UI over 3D objects.
func internal_to_screen(internal_pos: Vector2) -> Vector2:
	return internal_pos * float(pixel_scale) + position


## Converts a window position to SubViewport pixels for picking with the
## camera's own, *unsnapped* transform (what IsoCamera holds during the
## frame, before this node snaps it): the shown image is the unsnapped view
## drawn at the base position, so the sub-pixel image offset is left out.
## Use screen_to_internal() with the snapped camera instead.
func screen_to_pick(screen_pos: Vector2) -> Vector2:
	return (screen_pos - _base_position()) / float(pixel_scale)


## The mouse position for picking (screen_to_pick() of the window's mouse).
## TileCursor uses it every frame, so a still mouse stays exact while the
## camera pans.
func pointer_position() -> Vector2:
	return screen_to_pick(get_viewport().get_mouse_position())


func _process(_delta: float) -> void:
	_offset = Vector2.ZERO
	var cam: Camera3D = sub_viewport.get_camera_3d()
	if snap_camera and cam != null and cam.projection == Camera3D.PROJECTION_ORTHOGONAL:
		var current: Transform3D = cam.global_transform
		# Someone else moved the camera since we snapped it: that is the new
		# true position. Otherwise keep snapping from the remembered one.
		if cam != _camera or not current.is_equal_approx(_last_written):
			_unsnapped = current
			_camera = cam
		var vp: Vector2i = sub_viewport.size
		var texel: float = PixelSnap.texel_size(cam.size, vp, cam.keep_aspect == Camera3D.KEEP_HEIGHT)
		var rem: Vector2 = PixelSnap.remainder(_unsnapped, texel, vp)
		cam.global_transform = PixelSnap.snapped(_unsnapped, texel, vp)
		_last_written = cam.global_transform
		_offset = PixelSnap.image_offset(rem, pixel_scale)
	position = _base_position() + _offset


func _layout() -> void:
	if sub_viewport == null:
		return
	var window: Vector2 = get_viewport().get_visible_rect().size
	var inner: Vector2i = Vector2i(ceili(window.x / float(pixel_scale)), ceili(window.y / float(pixel_scale)))
	var full: Vector2i = inner + Vector2i(margin_px, margin_px) * 2
	stretch_shrink = pixel_scale
	size = Vector2(full * pixel_scale)
	position = _base_position() + _offset
	if full != _internal:
		_internal = full
		internal_size_changed.emit(full)


func _base_position() -> Vector2:
	return -Vector2(margin_px, margin_px) * float(pixel_scale)


func _find_or_make_sub_viewport() -> SubViewport:
	for child: Node in get_children():
		if child is SubViewport:
			return child as SubViewport
	var sv: SubViewport = SubViewport.new()
	sv.name = "SubViewport"
	add_child(sv)
	return sv
