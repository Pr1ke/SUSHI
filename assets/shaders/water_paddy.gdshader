// Paddy water (ART section 7): a flat, slightly reflective tint over the mud.
// Sky colour shows more where the view is grazing, rice plants poke through,
// and rain rings appear when `rain` > 0 (M5 weather).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_disabled;

#include "res://assets/shaders/water_common.gdshaderinc"
#include "res://assets/shaders/pixel_detail.gdshaderinc"

uniform vec4 water_color : source_color = vec4(0.561, 0.827, 0.780, 1.0); // paddy_water
uniform vec4 sky_color : source_color = vec4(1.0, 0.953, 0.863, 1.0);
uniform vec4 highlight_color : source_color = vec4(0.910, 1.0, 0.973, 1.0);
uniform float base_alpha : hint_range(0.0, 1.0) = 0.74;
uniform float reflect_strength : hint_range(0.0, 1.0) = 0.18;
uniform float shimmer_strength : hint_range(0.0, 1.0) = 0.14;
// 0 = dry weather, 1 = heavy rain (ripple rings).
uniform float rain : hint_range(0.0, 1.0) = 0.0;
uniform float band_mid_level : hint_range(0.0, 1.0) = 0.75;

varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float rain_rings(vec2 p, float t) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	vec2 h = water_hash(cell) * 0.5 + 0.5;
	float phase = fract(t * 0.8 + h.x);
	float r = length(f - (0.25 + 0.5 * h)) - phase * 0.45;
	return (1.0 - smoothstep(0.0, 0.03, abs(r))) * (1.0 - phase);
}

void fragment() {
	vec3 scene = water_scene_world(SCREEN_UV, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	float depth = max(v_world.y - scene.y, 0.0);
	float t = TIME;
	vec3 col = water_color.rgb;
	bool px = pixel_detail > 0.5;
	ivec2 p = ivec2(floor(pd_pixel(v_world, INV_VIEW_MATRIX, PROJECTION_MATRIX, VIEWPORT_SIZE)));
	float bay = px ? pd_bayer(p) - 0.5 : 0.0;
	// Sky reflection band drifting slowly across the surface.
	float refl = water_noise(v_world.xz * 0.35 + vec2(t * 0.03, 0.0)) * 0.5 + 0.5;
	float refl_band = px ? step(0.6 + bay * 0.25, refl) * 1.6 : smoothstep(0.45, 0.75, refl);
	col = mix(col, sky_color.rgb, refl_band * reflect_strength);
	// Fine shimmer lines.
	float sh = water_noise(v_world.xz * vec2(2.0, 5.0) + vec2(t * 0.25, t * 0.1));
	float sh_line = px ? step(abs(sh), 0.02) * 2.5 : 1.0 - smoothstep(0.0, 0.05, abs(sh));
	col = mix(col, highlight_color.rgb, sh_line * shimmer_strength);
	if (rain > 0.0) {
		float rr = rain_rings(v_world.xz * 2.5, t) + rain_rings(v_world.xz * 2.5 + 7.3, t * 1.1);
		col = mix(col, highlight_color.rgb, clamp(rr, 0.0, 1.0) * rain);
	}
	// Thin bright edge where the water meets stems and bunds.
	float edge = 1.0 - smoothstep(0.0, 0.025, depth);
	if (px) {
		edge = step(depth, 0.02);
	}
	col = mix(col, highlight_color.rgb, edge * 0.6);
	ALBEDO = col;
	ALPHA = clamp(base_alpha + smoothstep(0.0, 0.25, depth) * 0.15 + edge * 0.3, 0.0, 1.0);
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	vec3 lc = LIGHT_COLOR / PI;
	if (LIGHT_IS_DIRECTIONAL) {
		float sh = smoothstep(0.3, 0.7, ATTENUATION);
		DIFFUSE_LIGHT += lc * mix(band_mid_level, 1.0, smoothstep(0.35, 0.45, ndl)) * mix(0.55, 1.0, sh);
	} else {
		DIFFUSE_LIGHT += lc * ATTENUATION * 0.5;
	}
}
