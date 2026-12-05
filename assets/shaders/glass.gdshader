// Tank glass (ART section 7): nearly clear, with a fresnel rim highlight on the
// silhouette and two stylized vertical glints. Slot `mat_glass`.
// render_priority on the material is 1, so it draws after the tank water.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_disabled, unshaded;

uniform vec4 tint : source_color = vec4(0.749, 0.937, 1.0, 1.0); // glass_tint
uniform vec4 rim_color : source_color = vec4(0.910, 1.0, 0.973, 1.0);
uniform float base_alpha : hint_range(0.0, 1.0) = 0.06;
uniform float rim_alpha : hint_range(0.0, 1.0) = 0.55;
uniform float rim_power : hint_range(0.5, 8.0) = 2.5;
uniform float glint_alpha : hint_range(0.0, 1.0) = 0.5;
// World-space direction the glints face (toward the camera's left side).
uniform vec3 glint_dir = vec3(0.0, 0.0, 1.0);
uniform float light_level : hint_range(0.0, 2.0) = 1.0;

void fragment() {
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float fres = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), rim_power);
	vec3 gd = normalize(glint_dir);
	float g = dot(normalize(wn.xz), gd.xz);
	float glint = smoothstep(0.955, 0.965, g) + smoothstep(0.86, 0.87, g) * (1.0 - smoothstep(0.885, 0.895, g)) * 0.7;
	glint *= step(abs(wn.y), 0.5);
	ALBEDO = mix(tint.rgb, rim_color.rgb, clamp(fres + glint, 0.0, 1.0)) * light_level;
	ALPHA = clamp(base_alpha + fres * rim_alpha + glint * glint_alpha, 0.0, 1.0);
}
