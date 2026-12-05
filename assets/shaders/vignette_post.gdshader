// Light vignette (ART section 4): darkens the corners toward the plum shadow
// tint. A 2 x 2 QuadMesh pinned to the screen, drawn last (render_priority max).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled;

uniform vec4 vignette_color : source_color = vec4(0.169, 0.133, 0.220, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 0.22;
// Distance from the centre (in half-diagonals) where darkening starts.
uniform float start : hint_range(0.0, 1.5) = 0.55;
uniform float softness : hint_range(0.05, 1.5) = 0.75;

void vertex() {
	POSITION = vec4(VERTEX.xy, 0.5, 1.0);
}

void fragment() {
	vec2 p = SCREEN_UV * 2.0 - 1.0;
	p.x *= VIEWPORT_SIZE.x / VIEWPORT_SIZE.y * 0.5625;
	float d = length(p) / 1.4142;
	ALBEDO = vignette_color.rgb;
	ALPHA = smoothstep(start, start + softness, d) * strength;
}
