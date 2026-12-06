// Stylized sea (ART section 7): depth-based colour bands (shallow, mid, deep),
// crisp shoreline foam from the depth difference, drifting wave streaks and
// sun sparkles. Use it on a large, lightly subdivided plane at sea level.
// The seabed must be opaque geometry underneath (the depth buffer drives the colour).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_disabled;

#include "res://assets/shaders/water_common.gdshaderinc"
#include "res://assets/shaders/pixel_detail.gdshaderinc"

group_uniforms colours;
uniform vec4 shallow_color : source_color = vec4(0.435, 0.839, 0.816, 1.0); // #6FD6D0
uniform vec4 mid_color : source_color = vec4(0.184, 0.639, 0.710, 1.0);     // #2FA3B5
uniform vec4 deep_color : source_color = vec4(0.106, 0.431, 0.541, 1.0);    // #1B6E8A
uniform vec4 foam_color : source_color = vec4(0.910, 1.0, 0.973, 1.0);      // #E8FFF8
// Water depth (m) where shallow turns to mid, and mid to deep.
uniform float shallow_depth = 0.32;
uniform float deep_depth = 1.05;
uniform float band_soft = 0.06;
// Opacity in the shallows and in deep water.
uniform float alpha_shallow : hint_range(0.0, 1.0) = 0.55;
uniform float alpha_deep : hint_range(0.0, 1.0) = 0.97;
group_uniforms foam;
// Depth (m) covered by the solid foam line at the shore.
uniform float foam_width = 0.09;
// Second, pulsing foam ring further out.
uniform float ring_depth = 0.22;
uniform float ring_speed = 0.45;
group_uniforms waves;
uniform float wave_height = 0.035;
uniform float wave_scale = 0.22;
uniform float wave_speed = 0.35;
uniform float streak_strength : hint_range(0.0, 1.0) = 0.4;
uniform float sparkle_strength : hint_range(0.0, 4.0) = 1.4;
// Toon light bands, matching toon_common.
uniform float band_mid_level : hint_range(0.0, 1.0) = 0.7;
uniform vec4 shadow_tint : source_color = vec4(0.357, 0.294, 0.541, 1.0);
uniform float shadow_tint_strength : hint_range(0.0, 2.0) = 0.25;
group_uniforms;

varying vec3 v_world;

float sea_height(vec2 xz, float t) {
	return (water_noise(xz * wave_scale + vec2(t * wave_speed, t * wave_speed * 0.6)) * 0.6
			+ water_noise(xz * wave_scale * 2.3 - vec2(t * wave_speed * 0.8, -t * wave_speed)) * 0.4);
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = sea_height(w.xz, TIME) * wave_height;
	VERTEX.y += h;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Normal from the height field (finite differences).
	float e = 0.4;
	float hx = sea_height(w.xz + vec2(e, 0.0), TIME) * wave_height;
	float hz = sea_height(w.xz + vec2(0.0, e), TIME) * wave_height;
	NORMAL = normalize(vec3(h - hx, e, h - hz));
}

void fragment() {
	vec3 scene = water_scene_world(SCREEN_UV, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	float depth = max(v_world.y - scene.y, 0.0);
	float t = TIME;
	// Pixel mode (ART section 4a): hard, Bayer-dithered band edges, one-pixel
	// foam lines and single-pixel twinkles on the world-anchored pixel grid.
	bool px = pixel_detail > 0.5;
	ivec2 p = ivec2(floor(pd_pixel(v_world, INV_VIEW_MATRIX, PROJECTION_MATRIX, VIEWPORT_SIZE)));
	float bay = px ? pd_bayer(p) - 0.5 : 0.0;

	// Wobble the depth a little so bands and foam aren't ruler-straight.
	float wob = water_noise(v_world.xz * 1.7 + vec2(t * 0.15, -t * 0.1)) * 0.05;
	float d = depth + wob;

	vec3 col;
	if (px) {
		float dd = d + bay * 0.1;
		col = dd < shallow_depth ? shallow_color.rgb : (dd < deep_depth ? mid_color.rgb : deep_color.rgb);
	} else {
		col = mix(shallow_color.rgb, mid_color.rgb, smoothstep(shallow_depth - band_soft, shallow_depth + band_soft, d));
		col = mix(col, deep_color.rgb, smoothstep(deep_depth - band_soft * 2.0, deep_depth + band_soft * 2.0, d));
	}

	// Drifting wave crests: thin, broken light lines in the open water.
	float s = water_noise(v_world.xz * vec2(0.32, 0.9) + vec2(t * 0.06, t * 0.03));
	float crest = px ? step(abs(s - 0.18), 0.012) : 1.0 - smoothstep(0.0, 0.035, abs(s - 0.18));
	float breakup = smoothstep(-0.1, 0.25, water_noise(v_world.xz * 0.8 + vec2(-t * 0.05, 3.0)));
	if (px) {
		breakup = step(0.5 + bay * 0.5, breakup);
	}
	float streak = crest * breakup * smoothstep(0.25, 0.6, depth);
	col = mix(col, shallow_color.rgb, px ? step(0.5, streak) * 0.8 : streak * streak_strength);

	// Shore foam: a solid line plus a ring that pulses outward.
	float foam_n = water_noise(v_world.xz * 3.1 + vec2(t * 0.3, t * 0.2)) * 0.035;
	float foam = 1.0 - smoothstep(foam_width - 0.015, foam_width + 0.015, d + foam_n);
	float ring_phase = fract(t * ring_speed);
	float ring_d = mix(foam_width, ring_depth, ring_phase);
	float ring = (1.0 - smoothstep(0.0, 0.025, abs(d + foam_n - ring_d))) * (1.0 - ring_phase) * 0.85;
	if (px) {
		foam = step(d + foam_n, foam_width);
		ring = step(abs(d + foam_n - ring_d), 0.014) * step(ring_phase + bay * 0.3, 0.75);
	}
	float foam_all = clamp(foam + ring, 0.0, 1.0);
	col = mix(col, foam_color.rgb, foam_all);

	ALBEDO = col;
	float a = mix(alpha_shallow, alpha_deep, smoothstep(0.0, deep_depth, depth));
	if (px) {
		float da = depth + bay * 0.1;
		a = da < shallow_depth ? alpha_shallow : (da < deep_depth ? mix(alpha_shallow, alpha_deep, 0.6) : alpha_deep);
	}
	ALPHA = max(a, foam_all);

	// Sun sparkles: sparse twinkling glints on wave tops (single pixels in
	// pixel mode, re-rolled a few times a second).
	float sparkle;
	if (px) {
		float tick = floor(t * 3.0);
		sparkle = step(pd_hash(p + ivec2(int(tick) * 7, int(tick) * 13)), 0.0012) * step(0.35, depth);
	} else {
		float sp = water_noise(v_world.xz * 6.0 + vec2(t * 0.6, -t * 0.4));
		float sp2 = water_noise(v_world.xz * 3.3 - vec2(t * 0.2, t * 0.5));
		sparkle = smoothstep(0.54, 0.6, sp) * smoothstep(0.1, 0.4, sp2) * smoothstep(0.3, 0.8, depth);
	}
	EMISSION = foam_color.rgb * sparkle * sparkle_strength;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	vec3 lc = LIGHT_COLOR / PI;
	if (LIGHT_IS_DIRECTIONAL) {
		float sh = smoothstep(0.3, 0.7, ATTENUATION);
		float b = mix(band_mid_level, 1.0, smoothstep(0.35, 0.45, ndl)) * mix(0.55, 1.0, sh);
		DIFFUSE_LIGHT += lc * b;
		float lum = dot(lc, vec3(0.299, 0.587, 0.114));
		DIFFUSE_LIGHT += shadow_tint.rgb * (1.0 - b) * shadow_tint_strength * lum;
	} else {
		DIFFUSE_LIGHT += lc * ATTENUATION * 0.5;
	}
}
