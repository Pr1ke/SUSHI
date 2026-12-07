// Tank water volume (ART section 7): a tinted volume whose fog thickens with the
// distance light travels through it, a rippling top surface with bright
// ripple lines, and faint caustic glints in the body. Caustics on the tank floor
// and on the fish come from the toon shader (instance uniform `caustics`).
//
// Use it on the closed water mesh inside a tank (slot `mat_water`). The glass
// is a separate, slightly larger mesh (glass.gdshader) drawn after it.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_disabled, unshaded;

#include "res://assets/shaders/water_common.gdshaderinc"
#include "res://assets/shaders/pixel_detail.gdshaderinc"

uniform vec4 water_color : source_color = vec4(0.184, 0.639, 0.710, 1.0);  // sea_mid
uniform vec4 deep_color : source_color = vec4(0.106, 0.431, 0.541, 1.0);   // sea_deep
uniform vec4 surface_color : source_color = vec4(0.435, 0.839, 0.816, 1.0); // sea_shallow
uniform vec4 highlight_color : source_color = vec4(0.910, 1.0, 0.973, 1.0); // sea_foam
// Fog per metre of water the view ray crosses.
uniform float fog_density = 0.7;
uniform float min_alpha : hint_range(0.0, 1.0) = 0.18;
uniform float max_alpha : hint_range(0.0, 1.0) = 0.86;
uniform float surface_alpha : hint_range(0.0, 1.0) = 0.42;
uniform float ripple_scale = 3.2;
uniform float ripple_speed = 0.6;
// Overall brightness (tracks the time of day; the rig sets it).
uniform float light_level : hint_range(0.0, 2.0) = 1.0;
// Murkiness 0..1, per tank (TankView sets it from clarity and nutrients:
// murky water turns greener and hides the fish, M1-02). An instance uniform,
// so every tank shares this one material.
instance uniform float murk : hint_range(0.0, 1.0) = 0.0;
// grass_dark (ART section 3): algae green.
uniform vec4 murk_color : source_color = vec4(0.184, 0.490, 0.310, 1.0);
// Extra fog per unit of murk (murky water hides the fish).
uniform float murk_fog = 2.2;

void fragment() {
	vec3 scene_v = water_scene_view(SCREEN_UV, INV_PROJECTION_MATRIX);
	float thickness = max(length(scene_v - VERTEX), 0.0);
	thickness = min(thickness, 2.5);
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 wpos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME;
	float m = clamp(murk, 0.0, 1.0);
	float fog = 1.0 - exp(-thickness * fog_density * (1.0 + m * murk_fog));
	vec3 base = mix(water_color.rgb, deep_color.rgb, smoothstep(0.2, 0.9, fog));
	if (pixel_detail > 0.5) {
		// Ordered (Bayer 4 x 4) dither toward the murk colour, so the tint stays
		// on palette pixels instead of a smooth blend (ART section 4a).
		ivec2 q = ivec2(FRAGCOORD.xy) % 4;
		int bi = q.x + q.y * 4;
		float bayer[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
		base = mix(base, murk_color.rgb, step((bayer[bi] + 0.5) / 16.0, m));
	} else {
		base = mix(base, murk_color.rgb, m * 0.7);
	}
	float a = mix(min(min_alpha + m * 0.4, max_alpha), max_alpha, fog);
	// Murky water is nearly opaque: the fish fade into it.
	a = mix(a, 0.97, m * 0.85);
	vec3 col = base;

	if (wn.y > 0.5) {
		// Top surface: lighter tint and ripple lines.
		float n1 = water_noise(wpos.xz * ripple_scale + vec2(t * ripple_speed, t * ripple_speed * 0.7));
		float n2 = water_noise(wpos.xz * ripple_scale * 1.9 - vec2(t * ripple_speed * 0.6, -t * ripple_speed));
		float lines = 1.0 - smoothstep(0.0, 0.06, abs(n1 + n2 * 0.5));
		if (pixel_detail > 0.5) {
			// One-pixel ripple lines (ART section 4a).
			lines = step(abs(n1 + n2 * 0.5), 0.035);
		}
		col = mix(surface_color.rgb, base, 0.35 + m * 0.5);
		col = mix(col, highlight_color.rgb, lines * 0.55);
		a = max(surface_alpha, a * 0.85) + lines * 0.25;
	} else {
		// Side: a soft vertical gradient (lighter near the top).
		col = mix(col, surface_color.rgb, 0.0);
		float glint = smoothstep(0.55, 0.62, water_noise(wpos.xz * 4.0 + vec2(wpos.y * 3.0 - t * 0.5, t * 0.3)));
		if (pixel_detail > 0.5) {
			glint = step(0.6, water_noise(wpos.xz * 4.0 + vec2(wpos.y * 3.0 - t * 0.5, t * 0.3)));
		}
		col += highlight_color.rgb * glint * 0.12;
	}
	ALBEDO = col * light_level;
	ALPHA = clamp(a, 0.0, 1.0);
}
