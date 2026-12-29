shader_type spatial;
#include "res://core/plain.gdshaderinc"
// Enamelled worlds of the orrery: bands or land, three colours, no texture.
uniform vec3 a : source_color = vec3(0.7, 0.5, 0.3);
uniform vec3 b : source_color = vec3(0.4, 0.25, 0.15);
uniform vec3 c : source_color = vec3(0.9, 0.85, 0.75);
uniform float bands = 0.0;   // 0 for land and sea, 1 for a gas giant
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
	at = normalize(VERTEX);
}

void fragment() {
	float n = noise(at * 3.0 + 7.0) * 0.6 + noise(at * 7.0) * 0.3 + noise(at * 15.0) * 0.1;
	float stripes = 0.5 + 0.5 * sin(at.y * 14.0 + n * 3.5);
	vec3 land = mix(to_light(a), to_light(b), smoothstep(0.48, 0.52, n));
	land = mix(land, to_light(c), smoothstep(0.78, 0.86, abs(at.y) + n * 0.12));
	vec3 gas = mix(mix(to_light(a), to_light(b), stripes), to_light(c), smoothstep(0.6, 0.9, noise(vec3(at.x * 3.0, at.y * 16.0, at.z * 3.0))) * 0.7);
	ALBEDO = to_screen(mix(land, gas, bands));
	ROUGHNESS = 0.28;
	METALLIC = 0.15;
	CLEARCOAT = 0.6;
	CLEARCOAT_ROUGHNESS = 0.1;
}
