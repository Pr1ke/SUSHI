// Toon shader with wind sway for bushes, crops and grass (ART section 8).
// Vertices bend in proportion to their height above the model's pivot, with a
// phase taken from the world position so neighbours don't move in lockstep.
// Works on plain MeshInstance3D and on MultiMesh instances.
shader_type spatial;

#define PD_FOLIAGE
#include "res://assets/shaders/toon_common.gdshaderinc"

group_uniforms sway;
uniform float sway_amplitude = 0.05;
uniform float sway_speed = 1.6;
// Height (m) over which the bend reaches full strength.
uniform float sway_height = 0.8;
uniform vec2 wind_dir = vec2(0.8, 0.6);
group_uniforms;

void vertex() {
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float h = clamp(VERTEX.y / sway_height, 0.0, 1.0);
	float phase = origin.x * 0.73 + origin.z * 1.11;
	float t = TIME * sway_speed + phase;
	float gust = sin(t) * 0.7 + sin(t * 2.3 + 1.3) * 0.3;
	vec3 world_off = vec3(wind_dir.x, 0.0, wind_dir.y) * gust * sway_amplitude * h * h;
	// World offset -> model space (models may be rotated or scaled).
	VERTEX += (inverse(MODEL_MATRIX) * vec4(world_off, 0.0)).xyz;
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
	// 0.6 = "soft outline" mask for the outline pass (outline_post.gdshader).
	ROUGHNESS = 0.6;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}
