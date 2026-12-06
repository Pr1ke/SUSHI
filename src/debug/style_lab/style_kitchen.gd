extends StyleLabScene
## Frame B of gate G1: the restaurant interior map (ART §13 revised, GDD §7.2,
## §9.3, §9.4). A hand-assembled showcase scene rendered as pixel art through
## the PixelViewport in style_kitchen.tscn; StyleKitchenLayout places it.
##
## Run it windowed:
##     godot --path . res://src/debug/style_lab/style_kitchen.tscn
## or capture it:
##     tools/style_lab.ps1 -Scene kitchen [-Camera overview|line|dining]
##
## See StyleLabScene for the arguments and keys.

@onready var rig: InteriorLightRig = $InteriorLightRig


## Camera presets: target point, orthographic size, yaw (degrees).
func presets() -> Dictionary:
	return {
		"overview": {"target": Vector3(-0.1, 0.9, -0.2), "size": 8.6, "yaw": 45.0},
		"line": {"target": Vector3(-0.6, 0.8, -2.0), "size": 5.0, "yaw": 45.0},
		"dining": {"target": Vector3(-0.6, 0.6, 1.2), "size": 5.0, "yaw": 45.0},
	}


func build_scene(root: Node3D) -> void:
	StyleKitchenLayout.new(root, rig).build()


func set_hour(h: float) -> void:
	super.set_hour(h)
	rig.hour = _hour
