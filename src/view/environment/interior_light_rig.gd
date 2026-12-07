class_name InteriorLightRig
extends Node3D
## Light and post-processing for a restaurant interior map (GDD §7.2, ART §4):
## the TimeOfDayRig's counterpart for closed rooms.
##
## - A warm, dark plum background around the room (the void beyond the walls),
##   so the room reads as a diorama.
## - A key light that comes in over the cut-low near walls, tinted by the time
##   of day (TimeOfDayRig.sample_keys), so the room still follows the clock.
## - Warm ambient light, and lanterns that stay lit all day (glow_energy never
##   drops below `min_glow`).
## - Lamps: add_lamp() puts a warm OmniLight3D at a lantern or heat lamp.
##
## Same Environment settings as the outdoor rig otherwise (linear tonemap, glow
## on emissive only, low SSAO, the plum/warm grading).

## Game hour, 0–24.
@export_range(0.0, 24.0, 0.05) var hour: float = 17.5:
	set(value):
		hour = fposmod(value, 24.0)
		if is_node_ready():
			apply_hour(hour)
## Lowest emissive strength (lanterns and heat lamps are always on indoors).
@export var min_glow: float = 1.3
## Background colour around the room.
@export var background: Color = Color("#2B2238")

var environment: Environment
var key_light: DirectionalLight3D
var _lamps: Array[OmniLight3D] = []
var _lamp_energy: Array[float] = []


func _ready() -> void:
	_build()
	apply_hour(hour)


## Adds a warm lamp at `pos` (world space, under a lantern or heat lamp).
func add_lamp(pos: Vector3, energy: float = 1.0, light_range: float = 3.0) -> OmniLight3D:
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.name = "Lamp%d" % _lamps.size()
	lamp.light_color = Palette.color("lantern_glow")
	lamp.omni_range = light_range
	lamp.omni_attenuation = 1.3
	lamp.shadow_enabled = false
	lamp.position = pos
	add_child(lamp)
	_lamps.append(lamp)
	_lamp_energy.append(energy)
	var glow: float = TimeOfDayRig.sample_keys(hour)["glow"]
	_apply_lamps(maxf(glow, min_glow))
	return lamp


## Removes every lamp added with [method add_lamp] (a room being rebuilt).
func clear_lamps() -> void:
	for lamp: OmniLight3D in _lamps:
		lamp.free()
	_lamps.clear()
	_lamp_energy.clear()


## Applies the time of day: key light colour and strength, lantern glow.
func apply_hour(h: float) -> void:
	var k: Dictionary = TimeOfDayRig.sample_keys(h)
	var sun: Color = k["sun"]
	# Daylight through the open side, warmed toward lamp light at night.
	var key_glow: float = k["glow"]
	var night: float = clampf((key_glow - 0.3) / 2.3, 0.0, 1.0)
	key_light.light_color = sun.lerp(Palette.color("lantern_glow"), 0.25 + 0.35 * night)
	key_light.light_energy = lerpf(0.85, 0.45, night)
	environment.ambient_light_color = Color("#B89AC8").lerp(Color("#6E5AA8"), night)
	environment.ambient_light_energy = lerpf(0.5, 0.6, night)
	var glow: float = maxf(key_glow, min_glow)
	ToonMaterials.set_toon_param(&"glow_energy", glow)
	ToonMaterials.set_toon_param(&"rim_color", Color("#FFE3B8"))
	for path: String in [ToonMaterials.WATER_TANK, ToonMaterials.GLASS]:
		(ToonMaterials.get_material(path) as ShaderMaterial).set_shader_parameter(&"light_level", 0.9)
	_apply_lamps(glow)


func _apply_lamps(glow: float) -> void:
	for i: int in _lamps.size():
		_lamps[i].light_energy = _lamp_energy[i] * clampf(glow / 2.0, 0.5, 1.3)


func _build() -> void:
	environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = background
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.glow_enabled = true
	environment.glow_normalized = false
	environment.glow_intensity = 0.6
	environment.glow_hdr_threshold = 1.05
	environment.glow_hdr_scale = 2.0
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	environment.ssao_enabled = true
	environment.ssao_radius = 0.6
	environment.ssao_intensity = 1.4
	environment.ssao_power = 1.4
	environment.ssao_light_affect = 0.15
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.04
	environment.adjustment_saturation = 1.08
	var world_env: WorldEnvironment = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = environment
	add_child(world_env)

	key_light = DirectionalLight3D.new()
	key_light.name = "KeyLight"
	key_light.shadow_enabled = true
	key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key_light.directional_shadow_max_distance = 50.0
	key_light.shadow_bias = 0.03
	key_light.shadow_normal_bias = 1.2
	key_light.shadow_blur = 0.6
	# From high over the cut-low near walls (+X, +Z), so the back walls catch
	# light and shadows fall toward them.
	var from_dir: Vector3 = Vector3(0.6, 0.8, 0.6).normalized()
	key_light.basis = Basis.looking_at(-from_dir, Vector3.UP)
	add_child(key_light)
