// Sky gradient (ART section 4): top, horizon and below-horizon colours plus a
// soft sun disc. With the orthographic camera the horizon is never in view; the
// sky mostly feeds the ambient light and the toon rim colour, and fills any
// gap at the map edge with the below-horizon (sea) colour.
shader_type sky;

uniform vec4 top_color : source_color = vec4(0.42, 0.62, 0.86, 1.0);
uniform vec4 horizon_color : source_color = vec4(1.0, 0.85, 0.66, 1.0);
uniform vec4 bottom_color : source_color = vec4(0.106, 0.431, 0.541, 1.0);
uniform float horizon_blend : hint_range(0.01, 1.0) = 0.45;
uniform float sun_size : hint_range(0.001, 0.2) = 0.035;
uniform float sun_energy : hint_range(0.0, 4.0) = 1.2;

void sky() {
	float y = EYEDIR.y;
	vec3 c = mix(horizon_color.rgb, top_color.rgb, smoothstep(0.0, horizon_blend, y));
	c = mix(c, bottom_color.rgb, smoothstep(0.0, -0.12, y));
	if (LIGHT0_ENABLED) {
		float sd = dot(EYEDIR, LIGHT0_DIRECTION);
		float disc = smoothstep(1.0 - sun_size, 1.0 - sun_size * 0.6, sd);
		c += LIGHT0_COLOR * disc * sun_energy;
	}
	COLOR = c;
}
