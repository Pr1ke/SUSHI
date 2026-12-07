class_name StyleLabScene
extends Node3D
## Shared base of the G1 style-lab scenes (the farm frame and the kitchen
## frame): camera presets at the ART §2 angles, the hour, outline and pixel
## options, and a few interactive keys.
##
## The scene renders inside a PixelViewport (ART §4a) when it has one as an
## ancestor container; `--pixel-scale=N` sets its scale (1 = smooth, full
## resolution, the pre-G1 look without pixel detail).
##
## User arguments (after `--`): --lab-camera=<preset>, --hour=<h>, --zoom=<size>,
## --pixel-scale=<1..4>, --no-outline, --no-vignette, plus StyleLabCapture's
## --shot/--size/--frames.
##
## Keys when run interactively: 1–9 presets, [ and ] change the hour,
## O toggles outlines, P cycles the pixel scale (1–4).

## ART §2: pitch −30°.
const PITCH_DEG: float = -30.0
## Camera distance from its target (orthographic: clipping and shadows only).
const CAMERA_DISTANCE: float = 30.0
## Pixel scale used when no argument is given (the recommended one).
const DEFAULT_PIXEL_SCALE: int = 3

@onready var camera: Camera3D = $Camera3D
@onready var post_fx: ScreenPostFx = $ScreenPostFx
@onready var world: Node3D = $World

var _preset: String = "overview"
var _zoom: float = -1.0
var _hour: float = 17.5
var _pixel_view: PixelViewport = null


func _ready() -> void:
	_pixel_view = _find_pixel_viewport()
	var px_scale: int = DEFAULT_PIXEL_SCALE
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--lab-camera="):
			_preset = arg.substr(13)
		elif arg.begins_with("--hour="):
			_hour = float(arg.substr(7))
		elif arg.begins_with("--zoom="):
			_zoom = float(arg.substr(7))
		elif arg.begins_with("--pixel-scale="):
			px_scale = clampi(int(arg.substr(14)), 1, 8)
		elif arg == "--no-outline":
			post_fx.outlines_enabled = false
		elif arg == "--no-vignette":
			post_fx.vignette_enabled = false
	build_scene(world)
	set_hour(_hour)
	set_pixel_scale(px_scale)
	apply_preset(_preset)


## Camera presets: {name: {"target": Vector3, "size": float, "yaw": float}}.
## Subclasses override it.
func presets() -> Dictionary:
	return {"overview": {"target": Vector3.ZERO, "size": 10.0, "yaw": 45.0}}


## Builds the scene content under `root`. Subclasses override it.
func build_scene(_root: Node3D) -> void:
	pass


## Sets the time of day. Subclasses forward it to their light rig.
func set_hour(h: float) -> void:
	_hour = fposmod(h, 24.0)


## Switches between pixel rendering (scale 2+) and the smooth look (scale 1).
func set_pixel_scale(px_scale: int) -> void:
	var pixel: bool = px_scale > 1
	if _pixel_view != null:
		_pixel_view.pixel_scale = px_scale
	var vp: Viewport = get_viewport()
	vp.msaa_3d = Viewport.MSAA_DISABLED if pixel else Viewport.MSAA_4X
	post_fx.pixel_mode = pixel
	PixelDetail.enable(pixel)


## Points the orthographic camera at a preset from presets() (ART §2 angles).
func apply_preset(preset_name: String) -> void:
	var all: Dictionary = presets()
	if not all.has(preset_name):
		push_warning("style lab: unknown camera preset '%s'" % preset_name)
		preset_name = str(all.keys()[0])
	_preset = preset_name
	var p: Dictionary = all[preset_name]
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	var preset_size: float = p["size"]
	var preset_yaw: float = p["yaw"]
	camera.size = _zoom if _zoom > 0.0 else preset_size
	camera.near = 1.0
	camera.far = 200.0
	camera.rotation_degrees = Vector3(PITCH_DEG, preset_yaw, 0.0)
	var target: Vector3 = p["target"]
	camera.position = target + camera.basis.z * CAMERA_DISTANCE


func _unhandled_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed:
		return
	var names: Array = presets().keys()
	if key.keycode >= KEY_1 and key.keycode <= KEY_9:
		var idx: int = key.keycode - KEY_1
		if idx < names.size():
			apply_preset(str(names[idx]))
	elif key.keycode == KEY_O:
		post_fx.outlines_enabled = not post_fx.outlines_enabled
	elif key.keycode == KEY_P and _pixel_view != null:
		set_pixel_scale(_pixel_view.pixel_scale % 4 + 1)
	elif key.keycode == KEY_BRACKETLEFT:
		set_hour(_hour - 0.5)
	elif key.keycode == KEY_BRACKETRIGHT:
		set_hour(_hour + 0.5)


func _find_pixel_viewport() -> PixelViewport:
	var n: Node = get_parent()
	while n != null:
		if n is PixelViewport:
			return n as PixelViewport
		n = n.get_parent()
	return null
