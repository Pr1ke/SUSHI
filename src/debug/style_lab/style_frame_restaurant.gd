class_name StyleFrameRestaurant
extends RefCounted
## The shack restaurant on the farm map (GDD §7.1, ART §13 revised at G1): a
## closed facade at the town edge, roof on, noren over the door, warm shoji
## windows and a paper lantern. Its interior is a separate map (the kitchen
## frame, StyleKitchen); clicking the facade opens it in the game.
## World positions assume the default camera (yaw 45°).

## Shack centre (tiles x 0..5, z −5..−1).
const CENTER: Vector3 = Vector3(2.5, 0.0, -3.0)

var _layout: StyleFrameLayout


func _init(layout: StyleFrameLayout) -> void:
	_layout = layout


## Builds the shack facade and its lantern.
func build() -> void:
	# Rotated 180°: the model's front (entrance, −Z) faces south toward the
	# camera. Every wall is full height and the roof is on.
	var shack: Node3D = _layout.place("building_shack", CENTER.x, CENTER.z, 180.0, 0.0)
	if shack != null:
		set_cutaway(shack, [], false)
	_add_lantern(Vector3(0.72, 2.36, -0.72))


## Shows the stub version of the named walls (and the full version of the
## others), and hides or shows the roof. Wall parts come in pairs:
## `wall_x` and `wall_x_stub`.
static func set_cutaway(shack: Node3D, cut_walls: Array, hide_roof: bool) -> void:
	for wall: String in ["wall_front", "wall_back", "wall_left", "wall_right"]:
		var full: Node3D = ModelLibrary.find_part(shack, wall)
		var stub: Node3D = ModelLibrary.find_part(shack, wall + "_stub")
		var cut: bool = cut_walls.has(wall)
		if full != null:
			full.visible = not cut
		if stub != null:
			stub.visible = cut
	var roof: Node3D = ModelLibrary.find_part(shack, "roof")
	if roof != null:
		roof.visible = not hide_roof


func _add_lantern(hook: Vector3) -> void:
	var lantern: Node3D = _layout.place("decor_lantern_paper", hook.x, hook.z, 0.0, hook.y)
	if lantern == null:
		return
	# A small, warm pool. Its energy follows the time of day (set_glow), so at
	# golden hour it is a faint glow and at night a clear dithered pool.
	var light: OmniLight3D = OmniLight3D.new()
	light.name = "LanternLight"
	light.light_color = Palette.color("lantern_glow")
	light.omni_range = 2.6
	light.omni_attenuation = 1.4
	light.shadow_enabled = false
	light.position = Vector3(0.0, -0.45, -0.3)
	lantern.add_child(light)
	_layout.lantern_lights.append(light)
