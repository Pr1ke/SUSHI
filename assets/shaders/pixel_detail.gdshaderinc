// Pixel-art texture detail (ART section 4a), shared by the toon shaders.
//
// Every surface keeps its palette swatch, but each pixel may switch to a
// neighbouring tone of the same swatch (or to an "alt" swatch for soft
// patches): grass blades and tufts, sand speckle, dirt pebbles, wood grain,
// roof tile courses, leaf clusters. The result is still on palette, and every
// mark is a whole internal pixel.
//
// Speckle patterns use the world-anchored view-plane pixel grid (pd_pixel):
// the same grid PixelSnap snaps the camera to, so one cell is exactly one
// internal pixel and nothing shimmers while panning. Line patterns (grain,
// tile courses) are laid out in world units and drawn one pixel thick with
// fwidth().
//
// Which pattern a surface gets comes from `detail_map`, a 64 x 16 texture with
// one texel per palette tone column (PixelDetail.gd builds it from swatch
// names): R = pattern kind, G = alt swatch cell index (255 = none).
//
// Use (fragment):
//     vec3 wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
//     vec2 pix = pd_pixel(v_world_pos, INV_VIEW_MATRIX, PROJECTION_MATRIX, VIEWPORT_SIZE);
//     vec2 uv = pd_apply(UV, v_world_pos, wn, pix);

uniform sampler2D detail_map : filter_nearest, repeat_disable, hint_default_black;
// 0 = off (smooth renders), 1 = on. PixelDetail.enable() sets it.
uniform float pixel_detail : hint_range(0.0, 1.0) = 0.0;

const int PD_GRASS = 1;
const int PD_SAND = 2;
const int PD_PATH = 3;
const int PD_SOIL = 4;
const int PD_STONE = 5;
const int PD_WOOD = 6;
const int PD_ROOF = 7;
const int PD_LEAVES = 8;
const int PD_CROP = 9;
const int PD_FABRIC = 10;

float pd_hash(ivec2 p) {
	uint h = uint(p.x) * 374761393u + uint(p.y) * 668265263u;
	h = (h ^ (h >> 13u)) * 1274126177u;
	h = h ^ (h >> 16u);
	return float(h & 65535u) / 65535.0;
}

float pd_hash_s(ivec2 p, int salt) {
	return pd_hash(p + ivec2(salt * 7919, salt * 3571));
}

// Smooth value noise in [0, 1] (world-space patches).
float pd_vnoise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	vec2 u = f * f * (3.0 - 2.0 * f);
	ivec2 c = ivec2(i);
	float a = pd_hash_s(c, 11);
	float b = pd_hash_s(c + ivec2(1, 0), 11);
	float d = pd_hash_s(c + ivec2(0, 1), 11);
	float e = pd_hash_s(c + ivec2(1, 1), 11);
	return mix(mix(a, b, u.x), mix(d, e, u.x), u.y);
}

// 4 x 4 Bayer threshold in [0, 1) for a pixel.
float pd_bayer(ivec2 p) {
	ivec2 q = ivec2(p.x & 3, p.y & 3);
	int i = q.x + q.y * 4;
	float m[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[i] + 0.5) / 16.0;
}

// World size of one pixel for an orthographic projection.
float pd_texel(mat4 proj, vec2 viewport_size) {
	return 2.0 / (abs(proj[1][1]) * viewport_size.y);
}

// World-anchored view-plane pixel coordinates (x right, y down) of a world
// point. Integer cells are exactly the screen pixels once the camera is
// snapped (PixelSnap).
vec2 pd_pixel(vec3 wp, mat4 inv_view, mat4 proj, vec2 viewport_size) {
	float texel = pd_texel(proj, viewport_size);
	vec3 r = normalize(inv_view[0].xyz);
	vec3 u = normalize(inv_view[1].xyz);
	return vec2(dot(wp, r), -dot(wp, u)) / texel;
}

vec2 pd_uv(ivec2 cell, int tone) {
	return (vec2(cell) * 16.0 + vec2(float(tone) * 4.0 + 2.0, 8.0)) / 256.0;
}

bool pd_seed(ivec2 p, float density) {
	return pd_hash(p) < density;
}

// Tone change (-1 lighter, +1 darker) for grass: blades two pixels tall with a
// shaded pixel beside them, plus dark specks.
int pd_grass(ivec2 p) {
	float dens = 0.05;
	if (pd_seed(p, dens) || pd_seed(p + ivec2(0, 1), dens)) {
		return -1;
	}
	if (pd_hash_s(p + ivec2(-1, 1), 5) < dens * 0.6) {
		return -1;
	}
	if (pd_seed(p + ivec2(-1, 0), dens) || pd_seed(p + ivec2(-1, 1), dens)) {
		return 1;
	}
	if (pd_hash_s(p, 3) < 0.025) {
		return 1;
	}
	return 0;
}

int pd_speckle(ivec2 p, float dark, float light) {
	float h = pd_hash(p);
	if (h < dark) {
		return 1;
	}
	if (h > 1.0 - light) {
		return -1;
	}
	return 0;
}

// Pebbles: a light pixel with a shaded pixel to its lower right.
int pd_pebbles(ivec2 p, float density) {
	if (pd_hash_s(p, 7) < density) {
		return -1;
	}
	if (pd_hash_s(p + ivec2(-1, -1), 7) < density || pd_hash_s(p + ivec2(0, -1), 7) < density) {
		return 1;
	}
	return 0;
}

// Wood: dashed grain lines along the boards, one pixel thick.
int pd_wood(vec3 wp, vec3 wn) {
	vec3 g = abs(wn.y) > 0.6 ? vec3(0.0, 0.0, 1.0) : normalize(cross(vec3(0.0, 1.0, 0.0), wn));
	vec3 a = normalize(cross(wn, g));
	float q = dot(wp, a) / 0.11;
	float fw = max(fwidth(q), 1e-4);
	int strip = int(floor(q));
	float along = dot(wp, g) / 0.5 + pd_hash(ivec2(strip, 17));
	if (fract(q) < fw && fract(along) < 0.6) {
		return 1;
	}
	// Rare light flecks.
	if (fract(q) > 0.45 && fract(q) < 0.45 + fw && fract(along * 1.7 + 0.3) < 0.18) {
		return -1;
	}
	return 0;
}

// Roof: tile courses (dark line under each course, light lip on top) with
// staggered joints.
int pd_roof(vec3 wp, vec3 wn) {
	vec3 t = abs(wn.y) > 0.98 ? vec3(1.0, 0.0, 0.0) : normalize(cross(vec3(0.0, 1.0, 0.0), wn));
	float course = wp.y / 0.105;
	float fwc = max(fwidth(course), 1e-4);
	int row = int(floor(course));
	float along = dot(wp, t) / 0.24 + ((row & 1) == 0 ? 0.0 : 0.5);
	float fwa = max(fwidth(along), 1e-4);
	float fc = fract(course);
	if (fc < fwc) {
		return 1;
	}
	if (fract(along) < fwa && fc < 0.7) {
		return 1;
	}
	if (fc > 1.0 - fwc) {
		return -1;
	}
	return 0;
}

// Fabric: a faint weave of darker pixels.
int pd_fabric(ivec2 p) {
	return ((p.x + p.y * 3) % 7 == 0 && pd_hash(p) < 0.5) ? 1 : 0;
}

// Returns the palette UV to use for this pixel.
vec2 pd_apply(vec2 uv, vec3 wp, vec3 wn, vec2 pix) {
	if (pixel_detail <= 0.0) {
		return uv;
	}
	vec2 c = uv * 16.0;
	ivec2 cell = ivec2(floor(c));
	int tone = int(floor(fract(c.x) * 4.0));
	vec4 rule = texelFetch(detail_map, ivec2(cell.x * 4 + tone, cell.y), 0);
	int kind = int(rule.r * 255.0 + 0.5);
	if (kind == 0) {
		return uv;
	}
#ifdef PD_FOLIAGE
	// Swaying foliage (bushes, tufts, crops) always gets leaf clusters.
	kind = PD_LEAVES;
#endif
	int alt = int(rule.g * 255.0 + 0.5);
	ivec2 p = ivec2(floor(pix));
	int d = 0;
	bool use_alt = false;
	if (kind == PD_GRASS) {
		float n = pd_vnoise(wp.xz * 0.42) * 0.7 + pd_vnoise(wp.xz * 1.3 + 5.0) * 0.3;
		use_alt = n + (pd_bayer(p) - 0.5) * 0.12 > 0.6;
		d = pd_grass(p);
	} else if (kind == PD_SAND) {
		d = pd_speckle(p, 0.05, 0.03);
	} else if (kind == PD_PATH) {
		float n = pd_vnoise(wp.xz * 0.9);
		use_alt = n + (pd_bayer(p) - 0.5) * 0.15 > 0.64;
		d = pd_pebbles(p, 0.018);
		if (d == 0) {
			d = pd_speckle(p, 0.06, 0.0);
		}
	} else if (kind == PD_SOIL) {
		d = pd_speckle(p, 0.12, 0.05);
	} else if (kind == PD_STONE) {
		d = pd_speckle(p, 0.06, 0.04);
	} else if (kind == PD_WOOD) {
		d = pd_wood(wp, wn);
	} else if (kind == PD_ROOF) {
		d = pd_roof(wp, wn);
	} else if (kind == PD_LEAVES) {
		float hb = pd_hash_s(ivec2(floor(vec2(p) * 0.5)), 9);
		d = hb < 0.14 ? -1 : (hb > 0.9 ? 1 : 0);
		if (d == 0) {
			d = pd_speckle(p, 0.0, 0.05);
		}
	} else if (kind == PD_CROP) {
		d = pd_speckle(p, 0.06, 0.1);
	} else if (kind == PD_FABRIC) {
		d = pd_fabric(p);
	}
	if (use_alt && alt < 255) {
		cell = ivec2(alt % 16, alt / 16);
	}
	return pd_uv(cell, clamp(tone + d, 0, 3));
}
