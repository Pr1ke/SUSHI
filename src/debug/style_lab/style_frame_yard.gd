class_name StyleFrameYard
extends RefCounted
## The farmyard part of the farm frame (GDD §7.1, §8.5, D18, D19): the export
## dock linked to the shack restaurant, a short belt bringing crates up to it,
## a carrier drone dropping a salmon crate onto it, and the small props that
## make the lawn feel lived in (flowers, fences, a signpost, barrels).
## Positions are world metres (1 tile = 1 m).

## Export dock centre (3 × 2 tiles, x −2..1, z 1..3), rotated 180° so its
## front edge (where belts feed it) faces south and the chute mouth faces the camera.
const DOCK: Vector3 = Vector3(-0.5, 0.0, 2.0)
## Belt column (tile x −1), from the bottom of the frame up to the dock.
const BELT_X: float = -0.5
const BELT_Z: Array[float] = [3.5, 4.5, 5.5, 6.5, 7.5, 8.5, 9.5]
## Top of the belt surface.
const BELT_TOP: float = 0.3
## Height of the dock deck.
const DECK_TOP: float = 0.22
## The drone model is small; drawn larger so it reads at the default zoom.
const DRONE_SCALE: float = 1.6

var _layout: StyleFrameLayout
var _root: Node3D


func _init(root: Node3D, layout: StyleFrameLayout) -> void:
	_root = root
	_layout = layout


## Builds the dock, belt, crates, drone and the lawn props.
func build() -> void:
	_layout.place("logistics_export_dock", DOCK.x, DOCK.z, 180.0)
	for z: float in BELT_Z:
		_layout.place("belt_straight", BELT_X, z)
	_layout.place("item_crate_rice", BELT_X, 3.75, 0.0, BELT_TOP)
	_layout.place("item_crate_salmon", BELT_X, 5.55, 0.0, BELT_TOP)
	_layout.place("item_crate_rice", BELT_X, 7.35, 0.0, BELT_TOP)
	# Crates on the deck: one on the roller ramp, a stack in the corner.
	_layout.place("item_crate_salmon", -0.35, 1.95, 0.0, DECK_TOP + 0.06)
	_layout.place("item_crate_rice", -1.55, 2.55, 8.0, DECK_TOP)
	_layout.place("item_crate_rice", -1.5, 2.52, -6.0, DECK_TOP + 0.34)
	_layout.place("item_crate_salmon", -1.55, 1.95, 4.0, DECK_TOP)
	_add_drone(Vector3(1.45, 1.85, 1.55), 225.0)
	_add_props()


func _add_drone(pos: Vector3, yaw: float) -> void:
	var drone: Node3D = _layout.place("drone_carrier", pos.x, pos.z, yaw, pos.y, DRONE_SCALE)
	if drone == null:
		return
	var crate: Node3D = ModelLibrary.instantiate("item_crate_salmon")
	# Undo the drone's scale, so the crate is the same size as the others.
	crate.scale = Vector3.ONE / DRONE_SCALE
	crate.position = Vector3(0.0, -0.12 - 0.36 / DRONE_SCALE, 0.0)
	drone.add_child(crate)
	for i: int in 4:
		var rotor: Node3D = ModelLibrary.find_part(drone, "rotor_%d" % i)
		if rotor != null:
			var spin: StyleLabSpin = StyleLabSpin.new()
			spin.target = rotor
			spin.axis = Vector3.UP
			spin.speed = 9.0 if i % 2 == 0 else -9.0
			drone.add_child(spin)


func _add_props() -> void:
	# Flowers along the path and around the shack, the dock and the paddy.
	var flowers: Array[Vector3] = [
		Vector3(2.4, 0.0, 0.3), Vector3(0.6, 0.0, 4.4), Vector3(2.5, 0.0, 2.6), Vector3(-2.7, 0.0, 3.6),
		Vector3(-4.2, 0.0, 2.6), Vector3(-9.2, 0.0, 1.1), Vector3(-6.3, 0.0, -4.4), Vector3(-1.9, 0.0, -4.8),
		Vector3(-4.6, 0.0, 0.4), Vector3(5.6, 0.0, 0.4), Vector3(-7.2, 0.0, 3.6), Vector3(3.3, 0.0, 5.2),
	]
	for i: int in flowers.size():
		var f: Vector3 = flowers[i]
		_layout.place("decor_flowers", f.x, f.z, float(i) * 47.0, INF, 0.9 + 0.1 * float(i % 3))
	# A low fence around the paddy's south side and along the path by the shack.
	for x: float in [-8.5, -7.5, -6.5, -5.5]:
		_layout.place("decor_fence", x, 2.65)
	for z: float in [0.5, 1.5]:
		_layout.place("decor_fence", 2.35, z, 90.0)
	_layout.place("decor_signpost", 2.45, 3.4, 180.0 + 35.0)
	_layout.place("decor_barrel", 0.85, -0.2, 0.0)
	_layout.place("decor_barrel", -2.45, -0.15, 40.0, INF, 0.9)
