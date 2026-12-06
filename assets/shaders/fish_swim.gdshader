// Fish swim cycle (ART section 7): a sine wave travels along the body, with an
// amplitude that grows toward the tail. Fish models face -Z (head) with the
// tail toward +Z, pivot at the body centre.
//
// MultiMesh custom data per fish (MultiMesh.use_custom_data = true):
//   x = phase offset (0..1), y = swim speed factor (0 = idle, 1 = cruise),
//   z = stress desaturation (0..1; ART: stressed fish desaturate by 30%).
// Plain MeshInstance3D (no custom data) swims at speed 1.
// Set the instance uniform `caustics` on the MultiMeshInstance3D for tank light.
shader_type spatial;

#include "res://assets/shaders/toon_common.gdshaderinc"

group_uniforms swim;
// Body half-length (m) at scale 1; the wave runs from -body_half to +body_half.
uniform float body_half = 0.3;
// Tail beats per second at speed 1.
uniform float beat_hz = 2.2;
// Sideways tail swing (m) at speed 1.
uniform float amplitude = 0.06;
// Waves along the body.
uniform float wave_count = 0.9;
group_uniforms;

varying float v_desat;

void vertex() {
	float phase = INSTANCE_CUSTOM.x * 6.2831853;
	float speed = INSTANCE_CUSTOM.y > 0.0 ? INSTANCE_CUSTOM.y : 1.0;
	v_desat = INSTANCE_CUSTOM.z;
	float along = clamp((VERTEX.z + body_half) / (2.0 * body_half), 0.0, 1.0);
	float amp = amplitude * (0.15 + 0.85 * along * along) * mix(0.35, 1.0, clamp(speed, 0.0, 1.5));
	float wave = sin(TIME * beat_hz * 6.2831853 * mix(0.5, 1.0, clamp(speed, 0.0, 1.5)) + phase
			- along * wave_count * 6.2831853);
	VERTEX.x += wave * amp;
	// Head counter-sway, so the fish wiggles instead of wagging.
	VERTEX.x -= wave * amplitude * 0.12 * (1.0 - along);
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 albedo;
	vec3 emission;
	v_pix = pd_pixel(v_world_pos, INV_VIEW_MATRIX, PROJECTION_MATRIX, VIEWPORT_SIZE);
	toon_surface(UV, FRAGCOORD.xy, NORMAL, VIEW, TIME, albedo, emission);
	float grey = dot(albedo, vec3(0.299, 0.587, 0.114));
	ALBEDO = mix(albedo, vec3(grey), clamp(v_desat, 0.0, 1.0) * 0.3);
	EMISSION = emission;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	SPECULAR = 0.0;
}
