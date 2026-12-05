class_name ToonMaterials
extends RefCounted
## The shared materials every model uses (ART §4–5), loaded once.
##
## Models exported by the Blender kit carry material *slot names*, not real
## materials: `palette`, `mat_foliage`, `mat_water`, `mat_glass`, `mat_emissive`.
## `for_slot()` maps a slot to the shared material, so one material serves
## hundreds of meshes and batching works. Tune the look in the `.tres` files
## under `res://assets/materials/`.

## Generic toon material (palette atlas, 3-band ramp, rim, caustics, fade).
const TOON: String = "res://assets/materials/toon.tres"
## Toon plus per-instance key colours (skin, outfit, hair, accent).
const CHARACTER: String = "res://assets/materials/toon_character.tres"
## Toon plus wind sway.
const FOLIAGE: String = "res://assets/materials/foliage.tres"
## Toon plus swim cycle, for MultiMesh fish schools.
const FISH: String = "res://assets/materials/fish.tres"
## Tank water volume (fog, caustic glints, ripples).
const WATER_TANK: String = "res://assets/materials/water_tank.tres"
## Paddy water (flat reflective tint).
const WATER_PADDY: String = "res://assets/materials/water_paddy.tres"
## Open sea (waves, depth colour, shore foam).
const WATER_SEA: String = "res://assets/materials/water_sea.tres"
## Tank glass (fresnel rim highlight).
const GLASS: String = "res://assets/materials/glass.tres"

static var _cache: Dictionary = {}


## Returns the shared material at `path` (cached).
static func get_material(path: String) -> Material:
	if not _cache.has(path):
		_cache[path] = load(path) as Material
	return _cache[path]


## Returns the shared material for a model's material slot name.
## `character` picks the key-colour toon variant for the `palette` slot.
## `water` picks which water material the `mat_water` slot gets.
static func for_slot(slot: String, character: bool = false, water: String = WATER_TANK) -> Material:
	match slot:
		"palette", "mat_emissive":
			return get_material(CHARACTER if character else TOON)
		"mat_foliage":
			return get_material(FOLIAGE)
		"mat_water":
			return get_material(water)
		"mat_glass":
			return get_material(GLASS)
	push_warning("ToonMaterials: unknown material slot '%s', using toon" % slot)
	return get_material(TOON)


## Sets a shader parameter on every shared toon-family material (for example
## `glow_energy` from the time-of-day rig).
static func set_toon_param(param: StringName, value: Variant) -> void:
	for path: String in [TOON, CHARACTER, FOLIAGE, FISH]:
		var m: ShaderMaterial = get_material(path) as ShaderMaterial
		if m != null:
			m.set_shader_parameter(param, value)
