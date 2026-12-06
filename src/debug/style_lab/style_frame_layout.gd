class_name StyleFrameLayout
extends RefCounted
## Places everything in the G1 style frame (ART §13): coast, tank with salmon
## piped to a well pump, six rice tiles, the cutaway shack with three beans and
## a lantern, rocks and bushes. Positions are in metres (1 tile = 1 m).
##
## Camera at yaw 45° looks toward −X −Z: the screen top is the far (−X −Z)
## side, so the sea sits beyond the coast lines x = COAST_X and z = COAST_Z.

## Map bounds in tiles.
const MAP_MIN: Vector2i = Vector2i(-30, -30)
const MAP_SIZE: Vector2i = Vector2i(60, 60)
## Paddy block (3 × 2 tiles).
const PADDY_RECT: Rect2i = Rect2i(-8, 0, 3, 2)
## Rice stage per paddy tile, row by row (ART §13: mixed stages).
const RICE_STAGES: Array[int] = [3, 2, 1, 3, 3, 2]

var terrain: StyleLabTerrain
## Lantern lights; their energy follows the time of day (set_glow).
var lantern_lights: Array[OmniLight3D] = []
var _root: Node3D
var _rng: RandomNumberGenerator


## Builds the frame under `root`.
func build(root: Node3D) -> void:
	_root = root
	_rng = RandomNumberGenerator.new()
	_rng.seed = 20261205
	terrain = StyleLabTerrain.new(_map_rows(), MAP_MIN)
	var ground: MeshInstance3D = MeshInstance3D.new()
	ground.name = "Ground"
	ground.mesh = terrain.build_mesh()
	ground.material_override = ToonMaterials.get_material(ToonMaterials.TOON)
	root.add_child(ground)
	_add_sea()
	_add_paddy_water()
	_add_tank()
	_add_water_network()
	_add_rice()
	StyleFrameRestaurant.new(self).build()
	StyleFrameYard.new(root, self).build()
	_add_nature()


## Scales the lantern lights with the rig's glow level (0.2 noon .. 2.6 night):
## a faint pool at golden hour, a clear one at night.
func set_glow(glow: float) -> void:
	for light: OmniLight3D in lantern_lights:
		light.light_energy = 0.32 * glow


## The round tank (tiles x −4..−2, z −3..−1) with a salmon school and caustics.
func _add_tank() -> void:
	var tank: Node3D = place("tank_round", -3.0, -2.0, 0.0)
	if tank == null:
		return
	var floor_part: Node3D = ModelLibrary.find_part(tank, "floor")
	for mi: MeshInstance3D in ModelLibrary.mesh_instances(floor_part):
		mi.set_instance_shader_parameter(&"caustics", 1.0)
	var school: FishSchool = FishSchool.new()
	school.name = "SalmonSchool"
	school.count = 14
	school.seed_value = 3
	tank.add_child(school)
	for i: int in 240:
		school.simulate(1.0 / 30.0)


## Well pump (tile −8, −3) feeding the tank through a T; the T's branch runs
## south to the paddy. Pipe pieces: straight along X = yaw 90, T with its
## branch to the south = yaw −90 (models: straight along Z, T branch to +X).
func _add_water_network() -> void:
	var pump: Node3D = place("machine_well_pump", -7.5, -2.5, 0.0)
	if pump != null:
		var wheel: Node3D = ModelLibrary.find_part(pump, "wheel")
		if wheel != null:
			var spin: StyleLabSpin = StyleLabSpin.new()
			spin.target = wheel
			spin.axis = Vector3(0.0, 0.0, 1.0)
			spin.speed = 2.4
			pump.add_child(spin)
	place("pipe_straight", -6.5, -2.5, 90.0)
	place("pipe_t", -5.5, -2.5, -90.0)
	place("pipe_straight", -4.5, -2.5, 90.0)
	place("pipe_straight", -5.5, -1.5, 0.0)
	place("pipe_straight", -5.5, -0.5, 0.0)


## Six rice tiles in mixed stages (ART §13), on the paddy mud.
func _add_rice() -> void:
	var k: int = 0
	for z: int in range(PADDY_RECT.position.y, PADDY_RECT.end.y):
		for x: int in range(PADDY_RECT.position.x, PADDY_RECT.end.x):
			var stage: int = RICE_STAGES[k % RICE_STAGES.size()]
			place("crop_rice_stage%d" % stage, float(x) + 0.5, float(z) + 0.5, float((k * 7) % 4) * 90.0,
					StyleLabTerrain.PADDY_FLOOR)
			k += 1


func _map_rows() -> PackedStringArray:
	var rows: PackedStringArray = PackedStringArray()
	for j: int in MAP_SIZE.y:
		var z: int = MAP_MIN.y + j
		var row: String = ""
		for i: int in MAP_SIZE.x:
			var x: int = MAP_MIN.x + i
			row += _tile_kind(x, z)
		rows.append(row)
	return rows


func _tile_kind(x: int, z: int) -> String:
	if x < _coast_x(z) or z < _coast_z(x):
		return StyleLabTerrain.WATER
	if PADDY_RECT.has_point(Vector2i(x, z)):
		return StyleLabTerrain.PADDY
	if _is_path(x, z):
		return StyleLabTerrain.PATH
	return StyleLabTerrain.GRASS


## Western coast line (sea at −X, screen upper left). A rounded sine, so it
## steps at most one tile at a time and the terrain's corner cuts turn the
## steps into soft diagonals (G1 review: "the coastline is blocky").
func _coast_x(z: int) -> int:
	return roundi(-11.0 + 1.1 * sin(float(z) * 0.38 + 1.0))


## Northern coast line (sea at −Z, screen upper right).
func _coast_z(x: int) -> int:
	return roundi(-7.0 + 1.2 * sin(float(x) * 0.33 - 0.4))


func _is_path(x: int, z: int) -> bool:
	# From the shack door south, with a branch west past the dock to the paddy.
	if x == 1 and z >= -1 and z <= 9:
		return true
	if z == 5 and x >= -4 and x <= 1:
		return true
	return false


func _add_sea() -> void:
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(240.0, 240.0)
	plane.subdivide_width = 160
	plane.subdivide_depth = 160
	var sea: MeshInstance3D = MeshInstance3D.new()
	sea.name = "Sea"
	sea.mesh = plane
	sea.material_override = ToonMaterials.get_material(ToonMaterials.WATER_SEA)
	sea.position = Vector3(0.0, StyleLabTerrain.SEA_LEVEL, 0.0)
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(sea)


func _add_paddy_water() -> void:
	for r: Rect2i in terrain.paddy_rects():
		var plane: PlaneMesh = PlaneMesh.new()
		plane.size = Vector2(float(r.size.x), float(r.size.y))
		var w: MeshInstance3D = MeshInstance3D.new()
		w.name = "PaddyWater"
		w.mesh = plane
		w.material_override = ToonMaterials.get_material(ToonMaterials.WATER_PADDY)
		w.position = Vector3(float(r.position.x) + float(r.size.x) * 0.5, StyleLabTerrain.PADDY_WATER,
				float(r.position.y) + float(r.size.y) * 0.5)
		w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_root.add_child(w)


## Places a model at (x, z) on the ground, rotated by `yaw_deg`. Missing models
## are skipped with a warning so the lab still runs mid-pipeline.
func place(model_name: String, x: float, z: float, yaw_deg: float = 0.0, y: float = INF,
		scale: float = 1.0) -> Node3D:
	if not ModelLibrary.exists(model_name):
		push_warning("style_frame: model %s not built yet" % model_name)
		return null
	var n: Node3D = ModelLibrary.instantiate(model_name)
	var gy: float = terrain.height_at(x, z) if y == INF else y
	n.position = Vector3(x, gy, z)
	n.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	n.scale = Vector3.ONE * scale
	_root.add_child(n)
	return n


func _add_nature() -> void:
	# Shore rocks, half in the water.
	place("nature_rock_c", -7.0, -9.0, 20.0)
	place("nature_rock_a", -11.9, -1.6, 140.0)
	place("nature_rock_b", -10.6, -8.2, 60.0)
	place("nature_rock_a", 1.4, -7.3, -30.0, INF, 0.8)
	place("nature_rock_b", 6.3, -7.1, 10.0)
	place("nature_rock_c", -12.7, 5.0, 200.0)
	place("nature_rock_a", -2.6, -8.1, 75.0, INF, 1.2)
	# Bushes: a few around the farm, big ones framing the foreground corners.
	place("nature_bush_a", -9.0, -4.6, 0.0)
	place("nature_bush_b", -4.4, 4.4, 30.0)
	place("nature_bush_a", -1.4, -5.6, 70.0, INF, 0.9)
	place("nature_bush_b", 5.7, -1.0, 200.0)
	place("nature_bush_a", 3.6, 3.2, 120.0, INF, 1.1)
	place("nature_bush_b", -9.6, 3.4, 90.0)
	place("nature_bush_a", -2.1, 6.2, 10.0)
	place("nature_bush_a", 2.9, 8.4, 40.0, INF, 1.5)
	place("nature_bush_b", 3.8, 9.3, 150.0, INF, 1.2)
	place("nature_bush_a", 7.4, 0.8, 210.0, INF, 1.4)
	place("nature_bush_b", 8.0, 2.0, 15.0, INF, 1.2)
	place("nature_rock_b", 6.4, 2.2, 30.0, INF, 1.1)
	# Grass tufts scattered on open grass.
	for i: int in 70:
		var x: float = _rng.randf_range(-12.5, 12.0)
		var z: float = _rng.randf_range(-7.5, 12.0)
		var t: Vector2i = Vector2i(floori(x), floori(z))
		if terrain.tile(t) != StyleLabTerrain.GRASS or _reserved(x, z):
			continue
		place("nature_grass_tuft", x, z, _rng.randf_range(0.0, 360.0), INF, _rng.randf_range(0.8, 1.3))


## Keeps scatter off the tank, pump, pipes and shack footprints.
func _reserved(x: float, z: float) -> bool:
	var areas: Array[Rect2] = [
		Rect2(-4.4, -3.4, 2.8, 2.8),   # tank
		Rect2(-8.4, -3.4, 4.0, 1.8),   # pump + pipe
		Rect2(-6.4, -2.0, 0.9, 2.2),   # pipe branch to the paddy
		Rect2(-0.4, -5.4, 5.8, 4.6),   # shack
		Rect2(-2.2, 0.7, 3.4, 2.5),    # export dock
		Rect2(-1.1, 3.0, 1.2, 7.0),    # belt
	]
	for r: Rect2 in areas:
		if r.has_point(Vector2(x, z)):
			return true
	return false
