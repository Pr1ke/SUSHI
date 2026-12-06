// Toon shader for every palette-coloured model (props, machines, buildings).
// Lighting and the palette lookup live in toon_common.gdshaderinc.
shader_type spatial;

#include "res://assets/shaders/toon_common.gdshaderinc"

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 albedo;
	vec3 emission;
	vec3 wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	vec2 pix = pd_pixel(v_world_pos, INV_VIEW_MATRIX, PROJECTION_MATRIX, VIEWPORT_SIZE);
	v_pix = pix;
	vec2 uv = pd_apply(UV, v_world_pos, wn, pix);
	toon_surface(uv, FRAGCOORD.xy, NORMAL, VIEW, TIME, albedo, emission);
	ALBEDO = albedo;
	EMISSION = emission;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}
