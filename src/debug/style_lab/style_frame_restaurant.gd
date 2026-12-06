class_name StyleFrameRestaurant
extends RefCounted
## The shack restaurant in cutaway for the style frame (ART §13): walls facing
## the camera drop to stubs, the roof is hidden, and inside a chef bean works
## behind the counter while two customers sit on stools. A paper lantern glows
## by the door. World positions assume the default camera (yaw 45°).

## Shack centre (tiles x 0..5, z −5..−1).
const CENTER: Vector3 = Vector3(2.5, 0.0, -3.0)
## Floor height of the shack model.
const FLOOR_Y: float = 0.18

var _root: Node3D
var _layout: StyleFrameLayout


func _init(root: Node3D, layout: StyleFrameLayout) -> void:
	_root = root
	_layout = layout


## Builds the shack, its interior, the beans and the lantern.
func build() -> void:
	# Rotated 180°: the model's front (entrance, −Z) faces south toward the
	# camera, its −X wall faces east. Those two are the cutaway walls.
	var shack: Node3D = _layout.place("building_shack", CENTER.x, CENTER.z, 180.0, 0.0)
	if shack != null:
		set_cutaway(shack, ["wall_front", "wall_left"], true)
	var counter_z: float = -3.2
	_layout.place("restaurant_counter", 2.6, counter_z, 180.0, FLOOR_Y)
	for i: int in 4:
		_layout.place("restaurant_stool", 2.6 - 1.4 + float(i) * 0.93, -2.45, float(i) * 23.0, FLOOR_Y)
	_layout.place("machine_rice_cooker", 1.6, -4.5, 160.0, FLOOR_Y + 0.85)
	_add_beans()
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


func _add_beans() -> void:
	var chef: Node3D = BeanLook.build({"role": "chef", "hair": "none", "skin": "skin_light",
			"outfit": "noren_indigo", "hair_color": "wood_dark", "accent": "paper"})
	_put(chef, Vector3(2.35, FLOOR_Y + 0.49, -3.92), -150.0, BeanAnimator.State.WORK, 11)
	var guest_a: Node3D = BeanLook.build({"role": "customer", "hair": "bun", "skin": "skin_tan",
			"outfit": "ui_accent", "hair_color": "wood_dark", "accent": "paper"})
	_put(guest_a, Vector3(2.13, FLOOR_Y + 0.46, -2.45), -70.0, BeanAnimator.State.SIT, 23)
	var guest_b: Node3D = BeanLook.build({"role": "customer", "hair": "spiky", "skin": "skin_mid",
			"outfit": "ui_good", "hair_color": "nori", "accent": "tamago"})
	_put(guest_b, Vector3(3.06, FLOOR_Y + 0.46, -2.45), -140.0, BeanAnimator.State.SIT, 37)


func _put(bean: Node3D, pos: Vector3, yaw: float, state: BeanAnimator.State, seed_value: int) -> void:
	bean.position = pos
	bean.rotation_degrees = Vector3(0.0, yaw, 0.0)
	var anim: BeanAnimator = BeanAnimator.new()
	anim.state = state
	anim.seed_value = seed_value
	bean.add_child(anim)
	_root.add_child(bean)
	anim.advance(0.37)


func _add_lantern(hook: Vector3) -> void:
	var lantern: Node3D = _layout.place("decor_lantern_paper", hook.x, hook.z, 0.0, hook.y)
	if lantern == null:
		return
	var light: OmniLight3D = OmniLight3D.new()
	light.name = "LanternLight"
	light.light_color = Palette.color("lantern_glow")
	light.light_energy = 1.6
	light.omni_range = 3.2
	light.omni_attenuation = 1.2
	light.shadow_enabled = false
	light.position = Vector3(0.0, -0.45, 0.0)
	lantern.add_child(light)
	_layout.lantern_lights.append(light)
