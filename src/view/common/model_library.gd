class_name ModelLibrary
extends RefCounted
## Loads the scripted `.glb` models from `res://assets/models/` and gives them
## the shared toon materials (see ToonMaterials).
##
## Usage:
##     var tank: Node3D = ModelLibrary.instantiate("tank_round")
##     var fish_mesh: Mesh = ModelLibrary.mesh("fish_salmon")   # for a MultiMesh
##
## Model names follow ART §5: `<category>_<name>[_<variant>]`. Models whose name
## starts with `char_` get the character material (per-instance key colours).

## Folder holding the exported models.
const MODELS_DIR: String = "res://assets/models/"

static var _scenes: Dictionary = {}


## Returns true when `model_name`.glb exists.
static func exists(model_name: String) -> bool:
	return ResourceLoader.exists(MODELS_DIR + model_name + ".glb")


## Instantiates a model with the shared materials applied. `water` selects the
## material for the `mat_water` slot. Returns an empty Node3D (and an error) when
## the model is missing.
static func instantiate(model_name: String, water: String = ToonMaterials.WATER_TANK) -> Node3D:
	var scene: PackedScene = _scene(model_name)
	if scene == null:
		var empty: Node3D = Node3D.new()
		empty.name = model_name
		return empty
	var root: Node3D = scene.instantiate() as Node3D
	root.name = model_name
	apply_materials(root, model_name.begins_with("char_"), water)
	return root


## Returns the mesh of one part of a model (the first mesh when `part` is
## empty), for MultiMesh use. Its surfaces keep their imported slot materials;
## set a material_override on the MultiMeshInstance3D.
static func mesh(model_name: String, part: String = "") -> Mesh:
	var scene: PackedScene = _scene(model_name)
	if scene == null:
		return null
	var root: Node = scene.instantiate()
	var found: Mesh = null
	for mi: MeshInstance3D in _mesh_instances(root):
		if part == "" or mi.name == part:
			found = mi.mesh
			break
	root.free()
	return found


## Replaces each surface's imported material with the shared material for its
## slot name (the glTF material name).
static func apply_materials(root: Node, character: bool = false, water: String = ToonMaterials.WATER_TANK) -> void:
	for mi: MeshInstance3D in _mesh_instances(root):
		if mi.mesh == null:
			continue
		for i: int in mi.mesh.get_surface_count():
			var src: Material = mi.mesh.surface_get_material(i)
			var slot: String = src.resource_name if src != null else "palette"
			mi.set_surface_override_material(i, ToonMaterials.for_slot(slot, character, water))


## Returns every MeshInstance3D under `root` (including `root`).
static func mesh_instances(root: Node) -> Array[MeshInstance3D]:
	return _mesh_instances(root)


## Finds a descendant Node3D by name (models keep their Blender part names).
static func find_part(root: Node, part: String) -> Node3D:
	return root.find_child(part, true, false) as Node3D


static func _scene(model_name: String) -> PackedScene:
	if _scenes.has(model_name):
		return _scenes[model_name]
	var path: String = MODELS_DIR + model_name + ".glb"
	if not ResourceLoader.exists(path):
		push_error("ModelLibrary: missing model %s" % path)
		return null
	var scene: PackedScene = load(path) as PackedScene
	_scenes[model_name] = scene
	return scene


static func _mesh_instances(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if root is MeshInstance3D:
		out.append(root as MeshInstance3D)
	for child: Node in root.get_children():
		out.append_array(_mesh_instances(child))
	return out
