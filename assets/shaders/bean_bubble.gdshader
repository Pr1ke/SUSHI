// Bean bubbles and little effect sprites (ART §6, §8), drawn as pixel-crisp
// billboards inside the pixel viewport (ART §4a).
//
// The quad (a 1 x 1 QuadMesh) is anchored at its node's origin by the bottom
// centre and sized in screen pixels, not metres: one atlas texel covers k
// viewport pixels, where k = round(viewport height / design_height) (k = 1 at
// px3, so a texel is exactly one internal pixel at every zoom). The anchor is
// snapped to the pixel grid, so the icon never smears between pixels.
// It ignores depth (bubbles stay readable behind counters and walls) and
// lighting (they stay bright at night).
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// BubbleIcons atlas: COLUMNS x ROWS cells of cell_px texels.
uniform sampler2D atlas : source_color, filter_nearest;
uniform vec2 atlas_cells = vec2(8.0, 2.0);
uniform float cell_px = 16.0;
// Viewport height at which one texel is one pixel (px3 at 1080p).
uniform float design_height = 360.0;

// Atlas cell (column, row) of this instance.
instance uniform vec2 cell = vec2(0.0);
// Extra rise in texels (effects float up).
instance uniform float lift_px = 0.0;
// Fade, 0..1 (a dithered fade: pixels drop out in a 2 x 2 pattern).
instance uniform float opacity = 1.0;

void vertex() {
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0));
	vec4 above = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 1.0));
	vec2 ndc = clip.xy / clip.w;
	// Which way is "up" on screen in clip space (robust to a flipped Y).
	float up = above.y / above.w >= ndc.y ? 1.0 : -1.0;
	vec2 px = floor((ndc * 0.5 + 0.5) * VIEWPORT_SIZE);
	float k = max(1.0, round(VIEWPORT_SIZE.y / design_height));
	vec2 corner = (VERTEX.xy + vec2(0.0, 0.5)) * cell_px * k + vec2(0.0, floor(lift_px) * k);
	px += vec2(corner.x, corner.y * up);
	ndc = px / VIEWPORT_SIZE * 2.0 - 1.0;
	POSITION = vec4(ndc * clip.w, clip.z, clip.w);
	UV = (cell + UV) / atlas_cells;
}

void fragment() {
	vec4 c = texture(atlas, UV);
	ivec2 p = ivec2(FRAGCOORD.xy) % 2;
	float bayer = p.x == 0 ? (p.y == 0 ? 0.0 : 3.0) : (p.y == 0 ? 2.0 : 1.0);
	if (c.a < 0.5 || opacity < (bayer + 0.5) / 4.0) {
		discard;
	}
	ALBEDO = c.rgb;
	ALPHA = 1.0;
}
