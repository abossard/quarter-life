shader_type spatial;
// The lamp in the middle of the orrery: blown glass with weather in it.
render_mode unshaded, shadows_disabled;
#include "res://core/plain.gdshaderinc"
uniform float heat = 1.0;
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
	at = NORMAL;
}

void fragment() {
	float n = noise(at * 4.0 + vec3(0.0, TIME * 0.25, TIME * 0.1)) * 0.6 + noise(at * 9.0 - vec3(TIME * 0.3)) * 0.4;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	vec3 c = mix(vec3(1.0, 0.42, 0.08), vec3(1.0, 0.86, 0.5), smoothstep(0.3, 0.7, n));
	ALBEDO = to_screen((c * (1.4 + n) + vec3(1.0, 0.45, 0.12) * rim * 1.5) * heat);
}
