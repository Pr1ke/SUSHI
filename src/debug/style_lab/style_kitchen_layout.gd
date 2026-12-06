class_name StyleKitchenLayout
extends RefCounted
## Places everything in the G1 kitchen frame (ART §13 revised, GDD §7.2, §9.3,
## §9.4): the starter restaurant's interior map, a 10 × 7 room with the near
## walls cut low. Kitchen half along the back (−Z) wall: crates come in through
## the import hatch onto a belt, past the rice cooker to the nigiri station; a
## cook works the station and finished plates wait on the pass. Dining half in
## front: a server carries a plate to two customers at a table.
## Positions are world metres (1 tile = 1 m); the room's floor top is FLOOR_Y.

## Floor top of building_room_small.
const FLOOR_Y: float = 0.12
## Belt row (kitchen line) and the belt surface height above the floor.
const LINE_Z: float = -2.2
const BELT_TOP: float = 0.3
## Pass top above the floor.
const PASS_TOP: float = 0.89
## The table the server is heading to.
const TABLE_A: Vector3 = Vector3(1.3, 0.0, 2.3)
const TABLE_B: Vector3 = Vector3(-1.9, 0.0, 1.8)
## The pass runs along Z against the near (+X) stub wall, so it never hides
## the line behind it.
const PASS: Vector3 = Vector3(4.25, 0.0, -0.6)

var rig: InteriorLightRig
var _root: Node3D


func _init(root: Node3D, light_rig: InteriorLightRig) -> void:
	_root = root
	rig = light_rig


## Builds the room and everything in it.
func build() -> void:
	place("building_room_small", 0.0, 0.0, 0.0, 0.0)
	_kitchen_line()
	_pass_and_cook()
	_dining()
	_decor()


func _kitchen_line() -> void:
	# The import hatch sits in the back wall and faces into the room.
	place("kitchen_import_hatch", -3.6, -3.12, 180.0)
	# Belt along +X in front of the hatch (models run along Z: yaw −90 = +X).
	for x: float in [-3.5, -2.5, -1.5]:
		place("belt_straight", x, LINE_Z, -90.0)
	place("item_crate_rice", -3.3, LINE_Z, -90.0, FLOOR_Y + BELT_TOP)
	place("item_crate_salmon", -2.05, LINE_Z, -84.0, FLOOR_Y + BELT_TOP)
	# Rice cooker on a stand at the end of the belt, then one more belt piece
	# carrying cooked rice to the nigiri station.
	place("machine_stand", -0.5, LINE_Z, 0.0)
	place("machine_rice_cooker", -0.5, LINE_Z, 180.0, FLOOR_Y + 0.5)
	place("belt_straight", 0.5, LINE_Z, -90.0)
	place("station_nigiri", 2.5, -2.45, 180.0)
	# A small stack of crates waiting by the hatch, and the waste bin barrel.
	place("item_crate_salmon", -4.45, -1.3, 10.0)
	place("item_crate_rice", -4.4, -1.32, -5.0, FLOOR_Y + 0.34)
	place("item_crate_rice", -3.85, -1.0, 30.0)
	place("decor_barrel", 4.45, -3.0, 0.0)


func _pass_and_cook() -> void:
	# Model length runs along X; yaw −90 turns it along Z with the heat-lamp
	# bar (model +Z) on the room side, behind the plates as the camera sees it.
	place("restaurant_pass", PASS.x, PASS.z, -90.0)
	for z: float in [-1.5, -0.8, -0.1]:
		place("dish_salmon_nigiri", PASS.x - 0.05, PASS.z + z + 0.6, z * 70.0, FLOOR_Y + PASS_TOP)
	var cook: Node3D = BeanLook.build({"role": "chef", "hair": "short", "skin": "skin_light",
			"outfit": "noren_indigo", "hair_color": "ui_ink", "accent": "paper"})
	_put(cook, Vector3(2.15, FLOOR_Y, -1.55), 20.0, BeanAnimator.State.WORK, 11)


func _dining() -> void:
	for t: Vector3 in [TABLE_A, TABLE_B]:
		place("restaurant_table", t.x, t.z)
	# Two customers at table A (in front), in profile; table B waits for guests.
	place("restaurant_stool", TABLE_A.x - 0.75, TABLE_A.z, 0.0)
	place("restaurant_stool", TABLE_A.x + 0.75, TABLE_A.z, 40.0)
	var guest_a: Node3D = BeanLook.build({"role": "customer", "hair": "bun", "skin": "skin_tan",
			"outfit": "ui_accent", "hair_color": "wood_dark", "accent": "paper"})
	_put(guest_a, Vector3(TABLE_A.x - 0.75, FLOOR_Y + 0.46, TABLE_A.z), -90.0, BeanAnimator.State.SIT, 23)
	var guest_b: Node3D = BeanLook.build({"role": "customer", "hair": "spiky", "skin": "skin_mid",
			"outfit": "ui_good", "hair_color": "nori", "accent": "tamago"})
	_put(guest_b, Vector3(TABLE_A.x + 0.75, FLOOR_Y + 0.46, TABLE_A.z), 90.0, BeanAnimator.State.SIT, 37)
	place("dish_salmon_nigiri", TABLE_A.x - 0.2, TABLE_A.z - 0.15, 20.0, FLOOR_Y + 0.66)
	for dx: float in [-0.75, 0.75]:
		place("restaurant_stool", TABLE_B.x + dx, TABLE_B.z, dx * 30.0)
	# The server, on the way from the pass to table A, a plate in both hands.
	var server: Node3D = BeanLook.build({"role": "waiter", "hair": "bob", "skin": "skin_light",
			"outfit": "roof_teal", "hair_color": "wood_dark", "accent": "paper"})
	var body: Node3D = ModelLibrary.find_part(server, "body")
	if body != null and ModelLibrary.exists("dish_salmon_nigiri"):
		var plate: Node3D = ModelLibrary.instantiate("dish_salmon_nigiri")
		plate.position = BeanAnimator.CARRY_PLATE_POS
		body.add_child(plate)
	_put(server, Vector3(2.85, FLOOR_Y, 0.75), 135.0, BeanAnimator.State.CARRY_PLATE, 5)


func _decor() -> void:
	# Warm pools over the tables (the ceiling is cut away), paper lanterns on
	# the left wall, and the heat lamps over the pass.
	for t: Vector3 in [TABLE_A, TABLE_B]:
		rig.add_lamp(Vector3(t.x, 1.7, t.z), 1.3, 3.0)
	for z: float in [1.65, -0.45]:
		place("decor_lantern_paper", -4.66, z, 0.0, 2.4)
		rig.add_lamp(Vector3(-4.4, 1.7, z), 0.8, 2.2)
	rig.add_lamp(Vector3(PASS.x, 1.25, PASS.z), 0.9, 2.2)
	place("decor_noren_curtain", -4.78, -1.8, 90.0, FLOOR_Y)
	place("decor_menu_board", -0.3, -3.3, 180.0, FLOOR_Y + 1.35)
	place("decor_plant_pot", -4.45, 3.0, 0.0)
	place("decor_plant_pot", 4.4, 2.75, 70.0)
	place("decor_plant_pot", -4.5, 0.2, 140.0, INF, 0.8)


## Places a model at (x, z), rotated by `yaw_deg`, standing on `y` (the
## floor by default). Missing models are skipped with a warning.
func place(model_name: String, x: float, z: float, yaw_deg: float = 0.0, y: float = INF,
		scale: float = 1.0) -> Node3D:
	if not ModelLibrary.exists(model_name):
		push_warning("style_kitchen: model %s not built yet" % model_name)
		return null
	var n: Node3D = ModelLibrary.instantiate(model_name)
	n.position = Vector3(x, FLOOR_Y if y == INF else y, z)
	n.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	n.scale = Vector3.ONE * scale
	_root.add_child(n)
	return n


func _put(bean: Node3D, pos: Vector3, yaw: float, state: BeanAnimator.State, seed_value: int) -> void:
	bean.position = pos
	bean.rotation_degrees = Vector3(0.0, yaw, 0.0)
	var anim: BeanAnimator = BeanAnimator.new()
	anim.state = state
	anim.seed_value = seed_value
	bean.add_child(anim)
	_root.add_child(bean)
	anim.advance(0.37)
