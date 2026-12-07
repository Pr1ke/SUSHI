extends StyleLabScene
## Frame A of gate G1: the farm exterior (ART §13, amended at G1b). A
## hand-assembled showcase scene, not a sim scenario (M1-16 rebuilds it
## through sim commands). Rendered as pixel art through the PixelViewport in
## style_frame.tscn.
##
## Run it windowed:
##     godot --path . res://src/debug/style_lab/style_frame.tscn
## or capture it (tools/style_lab.ps1 wraps this):
##     godot --path . res://src/debug/style_lab/style_frame.tscn -- --shot=out/screens/x.png --lab-camera=overview
##
## See StyleLabScene for the arguments and keys.

@onready var rig: TimeOfDayRig = $TimeOfDayRig

var layout: StyleFrameLayout


## Camera presets: target point, orthographic size, yaw (degrees).
func presets() -> Dictionary:
	return {
		"overview": {"target": Vector3(-2.6, 0.0, -1.4), "size": 11.0, "yaw": 45.0},
		"default": {"target": Vector3(-1.4, 0.0, -1.6), "size": 22.0, "yaw": 45.0},
		"tank": {"target": Vector3(-3.0, 0.6, -2.0), "size": 5.5, "yaw": 45.0},
		"paddy": {"target": Vector3(-6.5, 0.4, 1.0), "size": 6.0, "yaw": 45.0},
		"shop": {"target": Vector3(2.5, 1.0, -3.0), "size": 6.5, "yaw": 45.0},
		"coast": {"target": Vector3(-6.0, -0.2, -7.5), "size": 8.0, "yaw": 45.0},
		"rotated": {"target": Vector3(-1.4, 0.0, -1.6), "size": 11.0, "yaw": 135.0},
	}


func build_scene(root: Node3D) -> void:
	rig.tilt_shift = false
	layout = StyleFrameLayout.new()
	layout.build(root)


func set_hour(h: float) -> void:
	super.set_hour(h)
	rig.hour = _hour
	if layout != null:
		layout.set_glow(rig.glow_level())
