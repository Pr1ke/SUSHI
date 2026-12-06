// Helpers shared by the water shaders: noise, scene depth reconstruction and a
// banded toon light() for transparent water surfaces.

uniform sampler2D water_depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

vec2 water_hash(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return -1.0 + 2.0 * fract(sin(p) * 43758.5453123);
}

// Gradient noise in [-1, 1].
float water_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(dot(water_hash(i + vec2(0.0, 0.0)), f - vec2(0.0, 0.0)),
			dot(water_hash(i + vec2(1.0, 0.0)), f - vec2(1.0, 0.0)), u.x),
			mix(dot(water_hash(i + vec2(0.0, 1.0)), f - vec2(0.0, 1.0)),
			dot(water_hash(i + vec2(1.0, 1.0)), f - vec2(1.0, 1.0)), u.x), u.y);
}

// World-space position of the opaque surface behind this pixel.
vec3 water_scene_world(vec2 screen_uv, mat4 inv_proj, mat4 inv_view) {
	float d = texture(water_depth_tex, screen_uv).r;
	vec4 v = inv_proj * vec4(screen_uv * 2.0 - 1.0, d, 1.0);
	v.xyz /= v.w;
	return (inv_view * vec4(v.xyz, 1.0)).xyz;
}

// View-space position of the opaque surface behind this pixel.
vec3 water_scene_view(vec2 screen_uv, mat4 inv_proj) {
	float d = texture(water_depth_tex, screen_uv).r;
	vec4 v = inv_proj * vec4(screen_uv * 2.0 - 1.0, d, 1.0);
	return v.xyz / v.w;
}
