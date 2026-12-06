// Toon shader for the bean folk: toon.gdshader plus per-instance key colours
// (skin, outfit, hair, accent) for palette swaps without extra materials.
// Set them with GeometryInstance3D.set_instance_shader_parameter("key_outfit", c).
shader_type spatial;

#define TOON_KEYS
#include "res://assets/shaders/toon_common.gdshaderinc"

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 albedo;
	vec3 emission;
	v_pix = pd_pixel(v_world_pos, INV_VIEW_MATRIX, PROJECTION_MATRIX, VIEWPORT_SIZE);
	toon_surface(UV, FRAGCOORD.xy, NORMAL, VIEW, TIME, albedo, emission);
	ALBEDO = albedo;
	EMISSION = emission;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}
