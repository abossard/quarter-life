shader_type spatial;
#include "res://core/plain.gdshaderinc"
// Brass inlay in black marble: an astrolabe four metres wide. UV 0..1 over the square that holds the disc.
uniform vec3 stone : source_color = vec3(0.035, 0.045, 0.075);
uniform vec3 pale : source_color = vec3(0.30, 0.33, 0.40);
uniform vec3 metal : source_color = vec3(0.78, 0.55, 0.24);
uniform float glow = 0.0;
uniform vec3 light : source_color = vec3(1.0, 0.7, 0.3);

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 345.45));
	p += dot(p, p + 34.345);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float line(float d, float w) {
	float e = fwidth(d);
	return 1.0 - smoothstep(w, w + e + 0.0005, abs(d));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float a = atan(p.y, p.x) / TAU + 0.5;
	float arc = r * TAU;
	float m = 0.0;
	for (int i = 0; i < 6; i++) {
		float rr = float[](0.985, 0.90, 0.72, 0.70, 0.42, 0.18)[i];
		m = max(m, line(r - rr, i == 0 ? 0.012 : 0.004));
	}
	// Degrees on the rim, twelve houses, a compass star.
	float deg = abs(fract(a * 72.0) - 0.5) / 72.0 * arc;
	m = max(m, line(abs(fract(a * 72.0 + 0.5) - 0.5) / 72.0 * arc, 0.0025) * step(0.90, r) * step(r, fract(a * 12.0 + 0.5) > 0.5 ? 0.985 : 0.95));
	m = max(m, line(abs(fract(a * 12.0 + 0.5) - 0.5) / 12.0 * arc, 0.004) * step(0.70, r) * step(r, 0.90));
	float point = 0.0;
	for (int k = 0; k < 2; k++) {
		float turn = k == 0 ? 0.0 : 0.125;
		float w = abs(fract((a + turn) * 4.0 + 0.5) - 0.5) / 4.0 * TAU;
		float reach = k == 0 ? 0.68 : 0.50;
		// Straight edges from the tip to the waist.
		float edge = (reach - r * cos(w)) * 0.24 - r * sin(w);
		float inside = smoothstep(0.0, 0.004, edge);
		float left = step(0.5, fract((a + turn) * 4.0 + 0.0));
		point = max(point, inside * (left > 0.5 ? 1.0 : 0.35) * (k == 0 ? 1.0 : 0.8));
		m = max(m, line(edge, 0.003) * step(0.02, r));
	}
	// Three orbits with a bead each.
	for (int k = 0; k < 3; k++) {
		vec2 o = vec2(0.10 * float(k) - 0.08, 0.05 * float(k));
		m = max(m, line(length(p - o) - (0.24 + 0.11 * float(k)), 0.0022) * (1.0 - step(0.72, r)));
	}
	float vein = smoothstep(0.03, 0.0, abs(noise(p * 5.0 + noise(p * 11.0)) - 0.5)) * 0.5;
	vec3 base = mix(to_light(stone), to_light(stone) * 3.5 + 0.01, vein * noise(p * 3.0));
	base = mix(base, to_light(pale) * (0.7 + 0.4 * noise(p * 9.0)), point * 0.75);
	base = mix(base, base * 1.8 + 0.01, step(0.72, r) * step(r, 0.90) * step(0.5, fract(a * 6.0)) * 0.8);
	float scuff = noise(p * 24.0) * 0.5 + noise(p * 60.0) * 0.5;
	ALBEDO = to_screen(mix(base, to_light(metal), m));
	METALLIC = m * 0.9;
	ROUGHNESS = mix(0.16 + scuff * 0.16, 0.3 + scuff * 0.2, m);
	SPECULAR = 0.55;
	EMISSION = to_screen(to_light(light) * m * glow);
}
