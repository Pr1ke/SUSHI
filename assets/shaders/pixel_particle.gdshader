// Pixel particles (ART section 4a, 7 and 8): splash droplets, bubbles, feed
// pellets and sparkles drawn as tiny pixel sprites by one MultiMesh (TankFx).
//
// Each instance is a 1 x 1 QuadMesh centred on its transform origin. The quad
// is sized in screen pixels, not metres: one atlas texel covers k viewport
// pixels, k = round(viewport height / design_height) (k = 1 at px3, so one
// texel is one internal pixel at every zoom), and the centre is snapped to the
// pixel grid, so a droplet is always a crisp 1 or 2 pixel dot on palette.
//
// MultiMesh data per instance:
//   COLOR             the palette colour of the sprite
//   INSTANCE_CUSTOM.x atlas cell (shape)
//   INSTANCE_CUSTOM.y opacity 0..1 (a dithered fade: pixels drop out in a 2 x 2 pattern)
//   INSTANCE_CUSTOM.z 1 = lit by the time of day (water), 0 = always bright (sparkles)
// The atlas alpha says which colour a texel takes: 1 = COLOR, 0.5 = highlight.
//
// It draws in the transparent pass (after the outline pass, so sprites get no
// outline), depth-tested against the opaque scene but not writing depth.
// TankFx uses two materials: render_priority -1 for bubbles inside the water
// (the tank water, priority 0, tints them) and 2 for sprites above it.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D atlas : source_color, filter_nearest;
// Atlas layout: cells in a row, cell_px texels square.
uniform float cells = 8.0;
uniform float cell_px = 7.0;
// Viewport height at which one texel is one pixel (px3 at 1080p).
uniform float design_height = 360.0;
// Colour of the highlight texels (sea_foam).
uniform vec4 highlight : source_color = vec4(0.910, 1.0, 0.973, 1.0);
// Brightness of lit sprites (TankFx copies the tank water's light_level).
uniform float light_level : hint_range(0.0, 2.0) = 1.0;

varying float v_opacity;
varying float v_lit;

void vertex() {
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0));
	vec4 above = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 1.0));
	vec2 ndc = clip.xy / clip.w;
	// Which way is "up" on screen in clip space (robust to a flipped Y).
	float up = above.y / above.w >= ndc.y ? 1.0 : -1.0;
	float k = max(1.0, round(VIEWPORT_SIZE.y / design_height));
	vec2 px = floor((ndc * 0.5 + 0.5) * VIEWPORT_SIZE / k) * k + 0.5 * k;
	px += vec2(VERTEX.x, VERTEX.y * up) * cell_px * k;
	ndc = px / VIEWPORT_SIZE * 2.0 - 1.0;
	POSITION = vec4(ndc * clip.w, clip.z, clip.w);
	UV = vec2((INSTANCE_CUSTOM.x + UV.x) / cells, UV.y);
	v_opacity = INSTANCE_CUSTOM.y;
	v_lit = INSTANCE_CUSTOM.z;
}

void fragment() {
	vec4 c = texture(atlas, UV);
	ivec2 p = ivec2(FRAGCOORD.xy) % 2;
	float bayer = p.x == 0 ? (p.y == 0 ? 0.0 : 3.0) : (p.y == 0 ? 2.0 : 1.0);
	if (c.a < 0.25 || v_opacity < (bayer + 0.5) / 4.0) {
		discard;
	}
	vec3 col = c.a > 0.75 ? COLOR.rgb : highlight.rgb;
	ALBEDO = col * mix(1.0, light_level, v_lit);
	ALPHA = 1.0;
}
