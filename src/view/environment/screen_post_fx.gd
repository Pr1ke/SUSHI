class_name ScreenPostFx
extends Node3D
## Screen-space post effects that Godot's Environment doesn't provide (ART §4):
## the outline pass and a light vignette.
##
## Both are 2 × 2 quads whose vertex shaders pin them to the screen, so this
## node can sit anywhere in the scene and works with any Camera3D. The outline
## draws first among transparent objects (render_priority −128) so water and
## glass draw over it; the vignette draws last (render_priority 127).
## Needs the Forward+ renderer (the outline reads the normal-roughness buffer).

## Material of the outline quad (outline_post.gdshader).
const OUTLINE_MATERIAL: String = "res://assets/materials/outline.tres"
## Material of the vignette quad (vignette_post.gdshader).
const VIGNETTE_MATERIAL: String = "res://assets/materials/vignette.tres"

## Shows the outline pass. Turn off on low-end machines (ART §4).
@export var outlines_enabled: bool = true:
	set(value):
		outlines_enabled = value
		if _outline != null:
			_outline.visible = value
## Shows the vignette.
@export var vignette_enabled: bool = true:
	set(value):
		vignette_enabled = value
		if _vignette != null:
			_vignette.visible = value

## Pixel-art mode (ART §4a): solid outlines exactly 1 internal pixel wide.
## Turn on when the scene renders inside a PixelViewport.
@export var pixel_mode: bool = false:
	set(value):
		pixel_mode = value
		if _outline != null:
			outline_material().set_shader_parameter(&"pixel_lines", value)

var _outline: MeshInstance3D
var _vignette: MeshInstance3D


func _ready() -> void:
	# A private copy, so pixel and smooth scenes can run side by side.
	var outline_mat: Material = (load(OUTLINE_MATERIAL) as Material).duplicate()
	_outline = _make_quad("OutlinePass", outline_mat)
	_outline.visible = outlines_enabled
	outline_material().set_shader_parameter(&"pixel_lines", pixel_mode)
	_vignette = _make_quad("VignettePass", load(VIGNETTE_MATERIAL) as Material)
	_vignette.visible = vignette_enabled


## Returns the outline material, to tune `line_width_px`, thresholds or colour.
func outline_material() -> ShaderMaterial:
	return _outline.material_override as ShaderMaterial


func _make_quad(node_name: String, material: Material) -> MeshInstance3D:
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = quad
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Never frustum-culled: the vertex shader places it on screen.
	mi.custom_aabb = AABB(Vector3(-1.0e5, -1.0e5, -1.0e5), Vector3(2.0e5, 2.0e5, 2.0e5))
	add_child(mi)
	return mi
