// Screen-space outline pass (ART section 4): edges from the depth buffer and the
// normal-roughness buffer, drawn in the dark plum outline colour, ~1.5 px at
// 1080p and scaled with the resolution.
//
// How it runs: a 2 x 2 QuadMesh with this material (see src/view/post/outline_pass.gd).
// The vertex shader pins it to the screen, so the node's position doesn't
// matter. render_priority is the lowest, so it draws first among transparent
// objects: water and glass draw over it and soften lines below the surface.
// It needs the Forward+ renderer (normal-roughness buffer).
//
// Line colour: the plum outline colour mixed a little with a darkened copy of
// the surface under it, so lines on grass read dark green-plum instead of a
// flat ink line ("soft outlines").
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D normal_tex : hint_normal_roughness_texture, filter_nearest, repeat_disable;
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest, repeat_disable;

uniform vec4 outline_color : source_color = vec4(0.169, 0.133, 0.220, 1.0);
// Line width in pixels at 1080p. Scales with the viewport height.
uniform float line_width_px : hint_range(0.5, 4.0) = 1.5;
// Pixel-art mode (ART section 4a): lines exactly 1 internal pixel wide, solid
// (no partial alpha), whatever the viewport height. ScreenPostFx.pixel_mode
// sets it.
uniform bool pixel_lines = false;
// Depth discontinuity (metres, second derivative) that starts a line.
uniform float depth_threshold : hint_range(0.005, 1.0) = 0.06;
// 1 - dot(n1, n2) that starts a crease line (0.3 is ~45 degrees).
uniform float normal_threshold : hint_range(0.01, 1.0) = 0.32;
// Crease lines are lighter than silhouettes.
uniform float crease_strength : hint_range(0.0, 1.0) = 0.6;
// Outline mask: surfaces that write ROUGHNESS below 0.8 (foliage, grass, thin
// parts) get only this much of a silhouette line and no crease lines. Toon
// surfaces write ROUGHNESS 1.0. The toon light() ignores roughness.
uniform float soft_line_strength : hint_range(0.0, 1.0) = 0.45;
uniform float opacity : hint_range(0.0, 1.0) = 0.9;
// How much of the underlying surface colour tints the line (0 = flat plum).
uniform float surface_tint : hint_range(0.0, 1.0) = 0.35;

void vertex() {
	POSITION = vec4(VERTEX.xy, 0.5, 1.0);
}

float linear_depth(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_tex, uv).r;
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return -v.z / v.w;
}

vec3 view_normal(vec2 uv) {
	return normalize(texture(normal_tex, uv).xyz * 2.0 - 1.0);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = vec2(line_width_px * VIEWPORT_SIZE.y / 1080.0) / VIEWPORT_SIZE;
	if (pixel_lines) {
		px = 1.0 / VIEWPORT_SIZE;
	}
	// Normal samples: half a line width away, or a whole pixel in pixel mode.
	float nstep = pixel_lines ? 1.0 : 0.5;
	vec2 hx = vec2(px.x, 0.0);
	vec2 hy = vec2(0.0, px.y);

	float dc = linear_depth(uv, INV_PROJECTION_MATRIX);
	float dl = linear_depth(uv - hx, INV_PROJECTION_MATRIX);
	float dr = linear_depth(uv + hx, INV_PROJECTION_MATRIX);
	float du = linear_depth(uv - hy, INV_PROJECTION_MATRIX);
	float dd = linear_depth(uv + hy, INV_PROJECTION_MATRIX);
	// Positive when this pixel is nearer than its neighbours: lines sit on the
	// near object's side of the silhouette. Zero on any flat plane.
	float lap = max(dl + dr - 2.0 * dc, 0.0) + max(du + dd - 2.0 * dc, 0.0);
	float depth_edge = smoothstep(depth_threshold, depth_threshold * 2.0, lap);

	vec3 nc = view_normal(uv);
	vec3 nr = view_normal(uv + hx * nstep);
	vec3 nd = view_normal(uv + hy * nstep);
	vec3 nl = view_normal(uv - hx * nstep);
	vec3 nu = view_normal(uv - hy * nstep);
	float ndiff = max(max(1.0 - dot(nc, nr), 1.0 - dot(nc, nd)), max(1.0 - dot(nc, nl), 1.0 - dot(nc, nu)));
	float crease = smoothstep(normal_threshold, normal_threshold + 0.2, ndiff) * crease_strength;
	// Ignore creases across big depth gaps (handled by depth) and on the far plane.
	float rough = texture(normal_tex, uv).w;
	float full = smoothstep(0.7, 0.9, rough);
	float edge = max(depth_edge * mix(soft_line_strength, 1.0, full), crease * full);
	if (dc > 900.0) {
		edge = 0.0;
	}

	vec3 under = texture(screen_tex, uv).rgb;
	vec3 col = mix(outline_color.rgb, under * outline_color.rgb * 2.2, surface_tint);
	if (pixel_lines) {
		// Solid 1 px lines. Creases look only right and down, so they stay one
		// pixel wide, and draw as a darker shade of the surface (selective
		// outlining); silhouettes use the plum line colour.
		float ndiff1 = max(1.0 - dot(nc, nr), 1.0 - dot(nc, nd));
		float cr = step(normal_threshold, ndiff1) * full * step(0.01, crease_strength);
		float valid = dc > 900.0 ? 0.0 : 1.0;
		cr *= valid;
		float sil = step(0.5, depth_edge) * valid;
		vec3 crease_col = mix(under * vec3(0.62, 0.56, 0.72), outline_color.rgb, 0.25);
		vec3 sil_col = mix(col, crease_col, 1.0 - full);
		ALBEDO = sil > 0.5 ? sil_col : crease_col;
		ALPHA = max(sil * mix(soft_line_strength, 1.0, full), cr) > 0.3 ? 1.0 : 0.0;
	} else {
		ALBEDO = col;
		ALPHA = clamp(edge * opacity, 0.0, 1.0);
	}
}
