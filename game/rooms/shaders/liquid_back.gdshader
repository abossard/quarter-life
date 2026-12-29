shader_type spatial;
// The far wall of a lit tank. Opaque and bright, so that whatever floats in front of it is a silhouette.
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;
#include "res://core/plain.gdshaderinc"

uniform vec3 color : source_color = vec3(0.45, 1.0, 0.2);
uniform float glow = 1.0;
uniform float phase = 0.0;
varying vec3 at;

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// A cylinder is thickest where its wall faces the eye.
	float thick = pow(clamp(abs(dot(normalize(NORMAL), VIEW)), 0.0, 1.0), 1.15);
	float v = fract(UV.y);
	vec3 p = at * vec3(3.0, 1.6, 3.0) - vec3(0.0, phase * 0.25, 0.0);
	float swirl = noise(p + noise(p * 1.7 + phase * 0.06) * 1.6);
	float veil = smoothstep(0.35, 0.8, swirl);
	float lamp = 0.35 + 0.9 * exp(-(1.0 - v) * 3.2) + 0.35 * exp(-v * 5.0);
	vec3 deep = to_light(color) * vec3(0.18, 0.42, 0.55);
	vec3 c = mix(deep, to_light(color), clamp(lamp * 0.7 + veil * 0.35, 0.0, 1.0));
	ALBEDO = to_screen(c * glow * thick * (lamp + veil * 0.45));
}
