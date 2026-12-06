// Shared toon lighting for every palette-coloured model (ART section 4).
//
// Include it from a spatial shader after the shader_type line:
//     #define TOON_KEYS        // optional: per-instance key-swatch colours (characters)
//     #include "res://assets/shaders/toon_common.gdshaderinc"
// then call toon_surface(UV) in fragment() and keep the light() below.
//
// Look:
// - 3-band light ramp (lit, mid, shadow) from N.L and the shadow map.
// - Shadowed and mid bands lean toward the plum shadow tint (#5B4B8A).
// - A soft sky-coloured rim on silhouettes.
// - Albedo from the palette atlas; atlas alpha < 1 marks emissive swatches.
// - Optional caustics (per instance) and a dithered fade for cutaway roofs.

render_mode cull_back, depth_draw_opaque, specular_disabled;

// Palette atlas: 16 x 16 cells, 4 tone columns per cell (palette_def.py).
uniform sampler2D palette_tex : source_color, filter_nearest, repeat_disable;

#include "res://assets/shaders/pixel_detail.gdshaderinc"

group_uniforms toon;
// Brightness of the middle band relative to full light.
uniform float band_mid_level : hint_range(0.0, 1.0) = 0.55;
// N.L above this is fully lit.
uniform float band_lit_threshold : hint_range(-1.0, 1.0) = 0.42;
// N.L above this is the middle band; below it is shadow.
uniform float band_mid_threshold : hint_range(-1.0, 1.0) = 0.02;
// Width of the soft step between bands (in N.L units).
uniform float band_softness : hint_range(0.0, 0.3) = 0.035;
// Pixel mode (ART section 4a): band and shadow edges become ordered (Bayer)
// dithering of this width (in N.L units) instead of a soft step. 0 = off.
uniform float band_dither : hint_range(0.0, 0.5) = 0.0;
// Plum shadow tint, added to shadowed and mid bands.
uniform vec4 shadow_tint : source_color = vec4(0.357, 0.294, 0.541, 1.0);
uniform float shadow_tint_strength : hint_range(0.0, 2.0) = 0.45;
group_uniforms rim;
uniform vec4 rim_color : source_color = vec4(0.80, 0.92, 1.0, 1.0);
uniform float rim_strength : hint_range(0.0, 2.0) = 0.22;
uniform float rim_power : hint_range(0.5, 8.0) = 3.0;
group_uniforms emission;
// Multiplier for emissive palette swatches (lanterns). The time-of-day rig
// raises it at dusk.
uniform float glow_energy : hint_range(0.0, 8.0) = 1.0;
group_uniforms caustics;
uniform vec4 caustic_color : source_color = vec4(0.85, 1.0, 0.98, 1.0);
uniform float caustic_energy : hint_range(0.0, 4.0) = 0.6;
uniform float caustic_scale = 2.2;
uniform float caustic_speed = 0.35;
group_uniforms;

// Per-instance: 1 = opaque. Lower values dither the surface away (cutaway roofs).
instance uniform float fade : hint_range(0.0, 1.0) = 1.0;
// Per-instance: caustics strength for surfaces under tank water (tank floors).
instance uniform float caustics : hint_range(0.0, 2.0) = 0.0;

#ifdef TOON_KEYS
// Key swatches (atlas row 15) are replaced by these per-instance colours.
instance uniform vec4 key_skin : source_color = vec4(0.949, 0.761, 0.608, 1.0);
instance uniform vec4 key_outfit : source_color = vec4(0.243, 0.557, 0.620, 1.0);
instance uniform vec4 key_hair : source_color = vec4(0.231, 0.184, 0.184, 1.0);
instance uniform vec4 key_accent : source_color = vec4(1.0, 0.953, 0.863, 1.0);
#endif

varying vec3 v_world_pos;
// World-anchored pixel coordinates (pd_pixel), written in fragment(), so the
// dither in light() stays glued to the world while the camera pans.
varying vec2 v_pix;

const float PALETTE_GRID = 16.0;
const float PALETTE_TONES = 4.0;

// Stable 4x4 Bayer threshold in [0, 1).
float toon_bayer4(vec2 frag) {
	ivec2 p = ivec2(mod(frag, 4.0));
	int i = p.x + p.y * 4;
	float m[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[i] + 0.5) / 16.0;
}

// Ramp a linear colour like the atlas does: 0 light, 1 base, 2 shade, 3 deep.
vec3 toon_tone(vec3 c, float tone) {
	if (tone < 0.5) {
		return mix(c, vec3(1.0, 0.97, 0.9), 0.18);
	} else if (tone < 1.5) {
		return c;
	} else if (tone < 2.5) {
		return c * vec3(0.80, 0.78, 0.88);
	}
	return c * vec3(0.62, 0.58, 0.76);
}

vec2 toon_hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

// Bright web of caustic lines: F2 - F1 of an animated Voronoi field.
float toon_caustic_layer(vec2 p, float t) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			vec2 h = toon_hash2(cell + o);
			vec2 pt = o + 0.5 + 0.4 * sin(t + 6.2831 * h);
			float d = length(pt - f);
			if (d < d1) {
				d2 = d1;
				d1 = d;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return 1.0 - smoothstep(0.0, 0.12, d2 - d1);
}

float toon_caustics(vec3 wp, float t) {
	vec2 p = wp.xz * caustic_scale + vec2(wp.y * 0.6);
	float a = toon_caustic_layer(p, t * caustic_speed * 6.0);
	float b = toon_caustic_layer(p * 1.37 + vec2(3.1, 1.7), -t * caustic_speed * 4.5);
	return clamp(a * 0.65 + b * 0.55, 0.0, 1.0);
}

// Albedo + emission from the palette atlas. Call it from fragment().
void toon_surface(vec2 uv, vec2 frag, vec3 normal, vec3 view, float time,
		out vec3 albedo, out vec3 emission) {
	if (fade < 0.999 && fade <= toon_bayer4(frag)) {
		discard;
	}
	vec4 tex = texture(palette_tex, uv);
	vec3 col = tex.rgb;
#ifdef TOON_KEYS
	if (uv.y * PALETTE_GRID >= 15.0) {
		float cx = uv.x * PALETTE_GRID;
		float tone = floor(fract(cx) * PALETTE_TONES);
		int key = int(floor(cx));
		vec3 k = key == 0 ? key_skin.rgb : (key == 1 ? key_outfit.rgb : (key == 2 ? key_hair.rgb : key_accent.rgb));
		col = toon_tone(k, tone);
	}
#endif
	albedo = col;
	float glow_mask = clamp((1.0 - tex.a) * 2.0, 0.0, 1.0);
	emission = col * glow_mask * glow_energy;
	// Rim: silhouettes catch a little sky light.
	float fres = pow(1.0 - clamp(dot(normal, view), 0.0, 1.0), rim_power);
	emission += rim_color.rgb * col * fres * rim_strength;
	if (caustics > 0.0) {
		emission += caustic_color.rgb * toon_caustics(v_world_pos, time) * caustics * caustic_energy;
	}
}

float toon_band(float x, vec2 frag) {
	if (band_dither > 0.0) {
		float b = (toon_bayer4(frag) - 0.5) * band_dither;
		float mid_d = step(band_mid_threshold, x + b);
		float lit_d = step(band_lit_threshold, x + b);
		return mid_d * band_mid_level + lit_d * (1.0 - band_mid_level);
	}
	float mid = smoothstep(band_mid_threshold - band_softness, band_mid_threshold + band_softness, x);
	float lit = smoothstep(band_lit_threshold - band_softness, band_lit_threshold + band_softness, x);
	return mid * band_mid_level + lit * (1.0 - band_mid_level);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	vec3 lc = LIGHT_COLOR / PI;
	if (LIGHT_IS_DIRECTIONAL) {
		// Shadow map: a soft step so shadow edges stay crisp but not aliased.
		float sh = smoothstep(0.3, 0.7, ATTENUATION);
		if (band_dither > 0.0) {
			sh = step(0.5 + (toon_bayer4(floor(v_pix)) - 0.5) * 0.8, ATTENUATION);
		}
		float b = toon_band(ndl, floor(v_pix)) * sh;
		DIFFUSE_LIGHT += lc * b;
		float lum = dot(lc, vec3(0.299, 0.587, 0.114));
		DIFFUSE_LIGHT += shadow_tint.rgb * (1.0 - b) * shadow_tint_strength * lum;
	} else {
		// Lanterns and lamps: banded falloff for a toon pool of light.
		float att = ATTENUATION;
		float stepped = smoothstep(0.02, 0.12, att) * 0.45 + smoothstep(0.25, 0.4, att) * 0.55;
		if (band_dither > 0.0) {
			float bd = toon_bayer4(floor(v_pix)) - 0.5;
			stepped = step(0.07 + bd * 0.08, att) * 0.45 + step(0.32 + bd * 0.14, att) * 0.55;
		}
		// Plain N.L (not half-lambert): surfaces facing away from a lamp, like
		// a roof above a hanging lantern, stay unlit.
		DIFFUSE_LIGHT += lc * toon_band(ndl, floor(v_pix)) * stepped;
	}
}
