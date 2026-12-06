class_name TimeOfDayRig
extends Node3D
## Sun, sky, ambient light and post-processing for the whole map (ART §4).
##
## Add one to a scene and set `hour` (0–24, game time). The rig builds its own
## WorldEnvironment and DirectionalLight3D and blends between the keyframes in
## `KEYS` (dawn peach, warm white day, amber golden hour, purple dusk, deep
## blue night). It also drives the shared materials: lantern glow strength,
## the toon rim colour (from the sky) and the tank water brightness.
##
## Scene-local on purpose: no project settings are needed.

## One keyframe per row. Colours are sRGB hex. `az` is the direction the sun
## comes FROM, in degrees from +Z toward +X; `elev` its height in degrees.
## `glow` scales emissive palette swatches (lanterns, windows).
const KEYS: Array[Dictionary] = [
	{"hour": 0.0, "elev": 40.0, "az": -20.0, "sun": "#7C87D9", "sun_e": 0.22, "amb": "#3E3F86", "amb_e": 0.75,
		"top": "#141A45", "hor": "#3A3473", "glow": 2.6, "water": 0.55},
	{"hour": 4.5, "elev": 30.0, "az": -40.0, "sun": "#7C87D9", "sun_e": 0.2, "amb": "#3E3F86", "amb_e": 0.7,
		"top": "#1C2253", "hor": "#4A3F7E", "glow": 2.4, "water": 0.55},
	{"hour": 6.0, "elev": 12.0, "az": -55.0, "sun": "#FFB49A", "sun_e": 0.55, "amb": "#B28DB8", "amb_e": 0.5,
		"top": "#8F9AD8", "hor": "#FFC2B0", "glow": 1.2, "water": 0.8},
	{"hour": 8.0, "elev": 38.0, "az": -35.0, "sun": "#FFF0DA", "sun_e": 0.8, "amb": "#9C97CF", "amb_e": 0.42,
		"top": "#7CC0EC", "hor": "#D6F1FF", "glow": 0.25, "water": 1.0},
	{"hour": 12.0, "elev": 55.0, "az": -5.0, "sun": "#FFF6E8", "sun_e": 0.85, "amb": "#9AA0D2", "amb_e": 0.42,
		"top": "#6FB7E8", "hor": "#D6F1FF", "glow": 0.2, "water": 1.05},
	{"hour": 16.0, "elev": 40.0, "az": 5.0, "sun": "#FFEBCB", "sun_e": 0.85, "amb": "#9690C9", "amb_e": 0.42,
		"top": "#79B6E2", "hor": "#FFE7C4", "glow": 0.3, "water": 1.0},
	{"hour": 17.5, "elev": 28.0, "az": 9.0, "sun": "#FFD397", "sun_e": 1.0, "amb": "#7E6CB8", "amb_e": 0.42,
		"top": "#7E9FD6", "hor": "#FFC98F", "glow": 1.4, "water": 0.95},
	{"hour": 19.5, "elev": 8.0, "az": 25.0, "sun": "#E9867A", "sun_e": 0.5, "amb": "#6B5BA6", "amb_e": 0.6,
		"top": "#4A3D85", "hor": "#E88E8C", "glow": 2.4, "water": 0.7},
	{"hour": 21.0, "elev": 40.0, "az": 20.0, "sun": "#7C87D9", "sun_e": 0.22, "amb": "#3E3F86", "amb_e": 0.75,
		"top": "#141A45", "hor": "#3A3473", "glow": 2.6, "water": 0.55},
	{"hour": 24.0, "elev": 40.0, "az": -20.0, "sun": "#7C87D9", "sun_e": 0.22, "amb": "#3E3F86", "amb_e": 0.75,
		"top": "#141A45", "hor": "#3A3473", "glow": 2.6, "water": 0.55},
]

## Game time in hours, 0–24. 17.5 is the golden-hour preset used by the style frame.
@export_range(0.0, 24.0, 0.05) var hour: float = 17.5:
	set(value):
		hour = fposmod(value, 24.0)
		if is_node_ready():
			apply_hour(hour)
## Tilt-shift depth of field (blurs the near and far bands). Off by default:
## ART §4a removes it from the pixel look (it fights the pixels).
@export var tilt_shift: bool = false:
	set(value):
		tilt_shift = value
		if is_node_ready():
			_update_dof()
## Distance from the camera to the point of focus, for the tilt-shift bands.
@export var focus_distance: float = 30.0:
	set(value):
		focus_distance = value
		if is_node_ready():
			_update_dof()
## Half-depth (m) of the sharp band around the focus distance.
@export var focus_half_depth: float = 9.0:
	set(value):
		focus_half_depth = value
		if is_node_ready():
			_update_dof()
## Covers the shadow range: set it to the camera distance plus the scene depth.
@export var shadow_distance: float = 50.0

var environment: Environment
var sun: DirectionalLight3D
var camera_attributes: CameraAttributesPractical
var _world_env: WorldEnvironment
var _sky_material: ShaderMaterial
var _glow: float = 1.0


func _ready() -> void:
	_build()
	apply_hour(hour)


## Applies the blended keyframe for `h` (hours) to the sun, sky, ambient light
## and shared materials.
func apply_hour(h: float) -> void:
	var k: Dictionary = sample_keys(h)
	_glow = k["glow"]
	var elev: float = deg_to_rad(DataRead.as_float(k["elev"]))
	var az: float = deg_to_rad(DataRead.as_float(k["az"]))
	var from_dir: Vector3 = Vector3(sin(az) * cos(elev), sin(elev), cos(az) * cos(elev)).normalized()
	sun.basis = Basis.looking_at(-from_dir, Vector3.UP if absf(from_dir.y) < 0.99 else Vector3.FORWARD)
	sun.light_color = k["sun"]
	sun.light_energy = DataRead.as_float(k["sun_e"])
	environment.ambient_light_color = k["amb"]
	environment.ambient_light_energy = DataRead.as_float(k["amb_e"])
	_sky_material.set_shader_parameter(&"top_color", k["top"])
	_sky_material.set_shader_parameter(&"horizon_color", k["hor"])
	var top: Color = k["top"]
	var hor: Color = k["hor"]
	ToonMaterials.set_toon_param(&"rim_color", top.lerp(hor, 0.5).lerp(Color.WHITE, 0.35))
	ToonMaterials.set_toon_param(&"glow_energy", DataRead.as_float(k["glow"]))
	var water: float = DataRead.as_float(k["water"])
	for path: String in [ToonMaterials.WATER_TANK, ToonMaterials.GLASS]:
		(ToonMaterials.get_material(path) as ShaderMaterial).set_shader_parameter(&"light_level", water)


func _build() -> void:
	_sky_material = ShaderMaterial.new()
	_sky_material.shader = load("res://assets/shaders/sky_gradient.gdshader") as Shader
	var sky: Sky = Sky.new()
	sky.sky_material = _sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_64

	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.tonemap_exposure = 1.0
	# Glow: subtle, only on emissive surfaces (HDR threshold above lit albedo).
	environment.glow_enabled = true
	environment.glow_normalized = false
	environment.glow_intensity = 0.7
	environment.glow_strength = 1.0
	environment.glow_bloom = 0.0
	environment.glow_hdr_threshold = 1.05
	environment.glow_hdr_scale = 2.0
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	environment.set_glow_level(0, 0.0)
	environment.set_glow_level(1, 1.0)
	environment.set_glow_level(2, 0.8)
	environment.set_glow_level(3, 0.6)
	environment.set_glow_level(4, 0.0)
	# SSAO: low intensity, contact shadows under props.
	environment.ssao_enabled = true
	environment.ssao_radius = 0.7
	environment.ssao_intensity = 1.6
	environment.ssao_power = 1.4
	environment.ssao_detail = 0.4
	environment.ssao_light_affect = 0.15
	# Colour grading: lifted (plum) shadows, slightly warm highlights.
	environment.adjustment_enabled = true
	environment.adjustment_brightness = 1.0
	environment.adjustment_contrast = 1.04
	environment.adjustment_saturation = 1.08
	environment.adjustment_color_correction = _grading_lut()

	_world_env = WorldEnvironment.new()
	_world_env.name = "WorldEnvironment"
	_world_env.environment = environment
	camera_attributes = CameraAttributesPractical.new()
	_world_env.camera_attributes = camera_attributes
	add_child(_world_env)

	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = shadow_distance
	sun.shadow_blur = 0.6
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.2
	sun.light_angular_distance = 0.5
	add_child(sun)
	_update_dof()


func _update_dof() -> void:
	if camera_attributes == null:
		return
	camera_attributes.dof_blur_far_enabled = tilt_shift
	camera_attributes.dof_blur_near_enabled = tilt_shift
	camera_attributes.dof_blur_far_distance = focus_distance + focus_half_depth
	camera_attributes.dof_blur_far_transition = focus_half_depth * 1.2
	camera_attributes.dof_blur_near_distance = maxf(focus_distance - focus_half_depth, 0.1)
	camera_attributes.dof_blur_near_transition = focus_half_depth * 0.8
	camera_attributes.dof_blur_amount = 0.045


func _grading_lut() -> GradientTexture1D:
	var g: Gradient = Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g.colors = PackedColorArray([Color(0.075, 0.055, 0.11), Color(0.52, 0.5, 0.475), Color(1.0, 0.985, 0.95)])
	var tex: GradientTexture1D = GradientTexture1D.new()
	tex.gradient = g
	tex.width = 256
	return tex


## Strength of emissive lights at the current hour (0.2 at noon, 2.6 at
## night), for scene lights that should follow the lanterns (lantern pools).
func glow_level() -> float:
	return _glow


## The keyframe blend for hour `h` (0–24): colours as Color, the rest as float.
## Shared with InteriorLightRig (the window light follows the sky).
static func sample_keys(h: float) -> Dictionary:
	var a: Dictionary = KEYS[0]
	var b: Dictionary = KEYS[KEYS.size() - 1]
	for i: int in range(KEYS.size() - 1):
		if h >= DataRead.as_float(KEYS[i]["hour"]) and h <= DataRead.as_float(KEYS[i + 1]["hour"]):
			a = KEYS[i]
			b = KEYS[i + 1]
			break
	var span: float = DataRead.as_float(b["hour"]) - DataRead.as_float(a["hour"])
	var t: float = 0.0 if span <= 0.0 else (h - DataRead.as_float(a["hour"])) / span
	t = t * t * (3.0 - 2.0 * t)
	var out: Dictionary = {}
	for key: String in a.keys():
		var va: Variant = a[key]
		var vb: Variant = b[key]
		if va is String:
			out[key] = Color.html(DataRead.as_string(va)).lerp(Color.html(DataRead.as_string(vb)), t)
		else:
			out[key] = lerpf(DataRead.as_float(va), DataRead.as_float(vb), t)
	return out
