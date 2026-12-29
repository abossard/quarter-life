shader_type spatial;
// The painted sky of the observatory. The stars turn round a pole; `activity` wakes them and sends shooting stars.
render_mode unshaded, cull_back, fog_disabled;
#include "res://core/plain.gdshaderinc"

uniform vec3 centre = vec3(0.0, 0.5, -10.0);   // world space, where the sky is seen from
uniform float turn = 0.0;
uniform float activity = 0.3;
uniform vec3 low : source_color = vec3(0.045, 0.085, 0.22);
uniform vec3 high : source_color = vec3(0.012, 0.022, 0.075);
uniform vec3 mist : source_color = vec3(0.22, 0.24, 0.48);

varying vec3 world;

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

float fbm(vec3 p) {
	return noise(p) * 0.5 + noise(p * 2.1) * 0.27 + noise(p * 4.3) * 0.15 + noise(p * 8.7) * 0.08;
}

vec3 stars(vec3 d, float scale, float size, float keep) {
	vec3 p = d * scale;
	vec3 cell = floor(p);
	float r = hash(cell);
	if (r > keep) {
		return vec3(0.0);
	}
	vec3 at = cell + 0.25 + 0.5 * vec3(hash(cell + 1.7), hash(cell + 5.1), hash(cell + 9.3));
	// Distance to the star as seen on the sphere, so that it is a disc and not a slice of a ball.
	float dist = length(normalize(at) - d) * scale;
	float px = length(fwidth(d)) * scale;
	float s = max(size * (0.5 + r / keep), px * 0.55);
	// Few are bright and most are faint, or the sky looks like confetti.
	float power = hash(cell + 13.0);
	power = 0.12 + 1.9 * power * power * power;
	float twinkle = 0.75 + 0.25 * sin(TIME * (1.0 + 4.0 * hash(cell + 3.0)) + r * 60.0);
	vec3 hue = mix(vec3(1.0, 0.82, 0.6), vec3(0.7, 0.85, 1.0), hash(cell + 21.0));
	return hue * smoothstep(s, s * 0.25, dist) * twinkle * power;
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 d = normalize(world - centre);
	float up = clamp(d.y, 0.0, 1.0);
	vec3 pole = normalize(vec3(0.25, 0.8, -0.55));
	float s = sin(turn);
	float c = cos(turn);
	vec3 q = d * c + cross(pole, d) * s + pole * dot(pole, d) * (1.0 - c);
	vec3 col = mix(to_light(low), to_light(high), smoothstep(0.05, 0.75, up));
	// The milky way, with a dark lane.
	float band = dot(q, normalize(vec3(0.75, 0.2, 0.62)));
	float cloud = fbm(q * 4.5 + 3.0);
	float way = exp(-band * band * 14.0) * smoothstep(0.28, 0.75, cloud);
	float lane = smoothstep(0.42, 0.62, fbm(q * 7.0 + 11.0)) * exp(-band * band * 60.0);
	col += to_light(mist) * way * (1.0 - 0.7 * lane) * 0.9;
	col += vec3(0.5, 0.24, 0.42) * way * smoothstep(0.55, 0.8, fbm(q * 6.0 + 30.0)) * 0.6;
	float lively = 0.8 + 0.9 * activity;
	col += stars(q, 22.0, 0.07, 0.07) * 3.2 * lively;
	col += stars(q, 48.0, 0.10, 0.10 + 0.1 * way) * 1.7 * lively;
	col += stars(q, 96.0, 0.15, 0.10 + 0.3 * way) * 0.9 * lively;
	// Shooting stars, more of them the busier the room is.
	for (int i = 0; i < 2; i++) {
		float t = TIME * 0.33 + float(i) * 0.5;
		float n = floor(t);
		float f = fract(t) * 4.0;
		vec3 k = vec3(n, float(i) * 7.0, 3.0);
		if (hash(k) < activity * 0.9 && f < 1.0) {
			vec3 a = normalize(vec3(hash(k + 1.0) - 0.5, 0.7, hash(k + 2.0) - 0.5));
			vec3 dir = normalize(vec3(hash(k + 3.0) - 0.5, -0.12, hash(k + 4.0) - 0.5));
			vec3 rel = d - (a + dir * f * 0.7);
			float along = dot(rel, dir);
			float off = length(rel - dir * along);
			col += vec3(0.9, 0.95, 1.0) * smoothstep(0.007, 0.0, off) * smoothstep(-0.28, 0.0, along) * step(along, 0.0) * (1.0 - f) * 4.0;
		}
	}
	ALBEDO = to_screen(col);
}
