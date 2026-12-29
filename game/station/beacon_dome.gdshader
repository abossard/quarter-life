shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;
#include "res://core/plain.gdshaderinc"
// Ribbed glass over a lamp that turns. The rib that faces the lamp flares, and so does the whole dome when the beam meets your eye.

uniform vec3 colour : source_color = vec3(1.0, 0.6, 0.1);
uniform float energy = 0.0;      // light that fills the dome
uniform float beam = 0.0;        // strength of the turning beam
uniform float angle = 0.0;       // where the beam points, radians round Y
varying vec3 at;
varying vec3 to_eye;

void vertex() {
	at = VERTEX;
	to_eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz - VERTEX;
}

void fragment() {
	vec2 dir = vec2(-sin(angle), -cos(angle));
	float face = max(dot(normalize(at.xz + vec2(1e-5)), dir), 0.0);
	float eye = max(dot(normalize(to_eye.xz), dir), 0.0);
	float lobe = pow(face, 5.0) * 1.6 + pow(eye, 24.0) * 5.0;
	float core = smoothstep(0.085, 0.0, abs(at.y - 0.112));
	float rim = pow(1.0 - clamp(dot(normalize(VIEW), NORMAL), 0.0, 1.0), 2.0);
	float lit = energy * (0.35 + 0.9 * core) + beam * (0.10 + lobe);
	ALBEDO = to_screen(to_light(colour) * 0.22);
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
	// Bright glass keeps its colour: a state must not burn to white.
	EMISSION = to_screen(mix(to_light(colour) * to_light(colour), to_light(colour), 0.35) * lit / (1.0 + 0.22 * lit) * 1.6);
	ALPHA = clamp(0.5 + rim * 0.4 + lit * 0.3, 0.0, 1.0);
}
