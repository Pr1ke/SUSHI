extends Node3D
## The G1 style frame (ART §13): a hand-assembled showcase scene, not a sim
## scenario (M1-16 rebuilds it through sim commands).
##
## Run it windowed:
##     godot --path . res://src/debug/style_lab/style_frame.tscn
## or capture it (tools/style_lab.ps1 wraps this):
##     godot --path . res://src/debug/style_lab/style_frame.tscn -- --shot=out/screens/x.png --camera=overview
##
## User arguments: --camera=<preset> (see PRESETS), --hour=<h>, --zoom=<ortho size>,
## --no-dof, --no-outline, --no-vignette, plus StyleLabCapture's --shot/--size/--frames.

## Camera presets: target point, orthographic size, yaw (degrees).
const PRESETS: Dictionary = {
	"overview": {"target": Vector3(-1.2, 0.0, -0.6), "size": 15.5, "yaw": 45.0},
	"default": {"target": Vector3(-1.2, 0.0, -0.6), "size": 22.0, "yaw": 45.0},
	"tank": {"target": Vector3(-3.0, 0.6, -2.0), "size": 5.5, "yaw": 45.0},
	"interior": {"target": Vector3(5.5, 0.6, -3.0), "size": 7.0, "yaw": 45.0},
	"paddy": {"target": Vector3(-6.5, 0.2, 1.0), "size": 6.0, "yaw": 45.0},
	"coast": {"target": Vector3(-6.0, -0.2, -7.5), "size": 8.0, "yaw": 45.0},
	"rotated": {"target": Vector3(-1.2, 0.0, -0.6), "size": 15.5, "yaw": 135.0},
}
## ART §2: pitch −30°.
const PITCH_DEG: float = -30.0
## Camera distance from its target (orthographic, so it only affects clipping and DOF).
const CAMERA_DISTANCE: float = 30.0

@onready var camera: Camera3D = $Camera3D
@onready var rig: TimeOfDayRig = $TimeOfDayRig
@onready var post_fx: ScreenPostFx = $ScreenPostFx
@onready var world: Node3D = $World

var _preset: String = "overview"
var _zoom: float = -1.0


func _ready() -> void:
	var vp: Viewport = get_viewport()
	vp.msaa_3d = Viewport.MSAA_4X
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--camera="):
			_preset = arg.substr(9)
		elif arg.begins_with("--hour="):
			rig.hour = float(arg.substr(7))
		elif arg.begins_with("--zoom="):
			_zoom = float(arg.substr(7))
		elif arg == "--no-dof":
			rig.tilt_shift = false
		elif arg == "--no-outline":
			post_fx.outlines_enabled = false
		elif arg == "--no-vignette":
			post_fx.vignette_enabled = false
	StyleFrameLayout.new().build(world)
	apply_preset(_preset)


## Points the orthographic camera at a preset from PRESETS (ART §2 angles).
func apply_preset(preset_name: String) -> void:
	if not PRESETS.has(preset_name):
		push_warning("style_frame: unknown camera preset '%s'" % preset_name)
		preset_name = "overview"
	var p: Dictionary = PRESETS[preset_name]
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = _zoom if _zoom > 0.0 else float(p["size"])
	camera.near = 1.0
	camera.far = 200.0
	camera.rotation_degrees = Vector3(PITCH_DEG, float(p["yaw"]), 0.0)
	var target: Vector3 = p["target"]
	camera.position = target + camera.basis.z * CAMERA_DISTANCE
	# Tilt-shift: sharp band around the target, scaled with the zoom.
	rig.focus_distance = CAMERA_DISTANCE
	rig.focus_half_depth = camera.size * 0.42


func _unhandled_input(event: InputEvent) -> void:
	# Small conveniences for looking around when run interactively.
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed:
		return
	var names: Array = PRESETS.keys()
	if key.keycode >= KEY_1 and key.keycode <= KEY_9:
		var idx: int = key.keycode - KEY_1
		if idx < names.size():
			apply_preset(str(names[idx]))
	elif key.keycode == KEY_T:
		rig.tilt_shift = not rig.tilt_shift
	elif key.keycode == KEY_O:
		post_fx.outlines_enabled = not post_fx.outlines_enabled
	elif key.keycode == KEY_BRACKETLEFT:
		rig.hour = rig.hour - 0.5
	elif key.keycode == KEY_BRACKETRIGHT:
		rig.hour = rig.hour + 0.5
