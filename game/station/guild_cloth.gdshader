shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://core/plain.gdshaderinc"
// The banner of a guild: a field of one or two colours, a gold hem and an emblem, all from the name of the group.
#include "res://station/state_glyph.gdshaderinc"

uniform vec3 field : source_color = vec3(0.4, 0.05, 0.05);
uniform vec3 second : source_color = vec3(0.8, 0.6, 0.2);
uniform int division = 0;         // 0 plain, 1 per pale, 2 chevron, 3 bend, 4 fess
uniform int emblem = 0;           // 0 gear, 1 key, 2 tower, 3 crossed quills, 4 star, 5 eye
uniform float unrolled = 1.0;
const vec2 SIZE = vec2(0.88, 1.90);

varying float deep;               // 0 on a fold … 1 in the valley beside it
varying vec2 at;                  // metres from the middle of the upper edge, y down

void vertex() {
	at = vec2(VERTEX.x, -VERTEX.y);
	float down = UV.y;
	float phase = MODEL_MATRIX[3].x + MODEL_MATRIX[3].z;
	// Heavy cloth: standing folds, and a slow breath through them.
	float folds = sin(at.x * 15.0 + 0.6) * 0.030 + sin(at.x * 31.0) * 0.008;
	deep = clamp(0.5 - folds * 13.0, 0.0, 1.0) * smoothstep(0.0, 0.5, down);
	float breath = sin(TIME * 0.8 + phase + at.y * 2.0) * 0.022 + sin(TIME * 1.31 + at.x * 4.0) * 0.008;
	VERTEX.z += folds * smoothstep(0.0, 0.5, down) + breath * down;
	float slope = (cos(at.x * 15.0 + 0.6) * 0.45 + cos(at.x * 31.0) * 0.25) * smoothstep(0.0, 0.5, down);
	NORMAL = normalize(vec3(-slope, 0.0, 1.0));
	VERTEX.y *= unrolled;
	VERTEX.z += 0.06 * sin(PI * clamp((1.0 - unrolled) * 2.0, 0.0, 1.0)) * down;
}

float bar(vec2 p, vec2 a, vec2 b, float w) { return glyph_bar(p, a, b, w); }

float box(vec2 p, vec2 b) { vec2 d = b - abs(p); return min(d.x, d.y); }

// > 0 is ink. p: -1 to 1, up is +y.
float device(vec2 p) {
	float r = length(p);
	if (emblem == 0) {
		float a = atan(p.y, p.x);
		float rim = 0.70 + 0.16 * smoothstep(-0.25, 0.25, cos(a * 10.0));
		return min(rim - r, r - 0.30);
	}
	if (emblem == 1) {
		vec2 q = vec2(p.x * 0.819 + p.y * 0.574, -p.x * 0.574 + p.y * 0.819);
		float ring = 0.12 - abs(length(q - vec2(0.0, 0.55)) - 0.27);
		float shaft = bar(q, vec2(0.0, 0.25), vec2(0.0, -0.85), 0.085);
		return max(max(ring, shaft), max(box(q - vec2(0.20, -0.75), vec2(0.20, 0.08)), box(q - vec2(0.15, -0.48), vec2(0.15, 0.08))));
	}
	if (emblem == 2) {
		float body = box(p + vec2(0.0, 0.18), vec2(0.40, 0.66));
		float top = box(p - vec2(0.0, 0.48), vec2(0.56, 0.16));
		float teeth = min(box(p - vec2(0.0, 0.74), vec2(0.56, 0.12)), 0.12 - abs(mod(p.x + 0.217, 0.434) - 0.217));
		float door = max(0.17 - length(p + vec2(0.0, 0.42)), box(p + vec2(0.0, 0.66), vec2(0.17, 0.24)));
		return min(max(max(body, top), teeth), -door);
	}
	if (emblem == 3) {
		vec2 q = vec2(abs(p.x), p.y);
		float shaft = bar(vec2(p.x, p.y), vec2(-0.62, -0.78), vec2(0.50, 0.55), 0.045);
		shaft = max(shaft, bar(vec2(-p.x, p.y), vec2(-0.62, -0.78), vec2(0.50, 0.55), 0.045));
		vec2 d = q - vec2(0.44, 0.46);
		vec2 e = vec2(d.x * 0.766 - d.y * 0.643, d.x * 0.643 + d.y * 0.766);
		float vane = 0.42 - length(vec2(e.x * 2.6, e.y));
		return max(shaft, min(vane, abs(e.x) - 0.02));
	}
	if (emblem == 4) {
		float a = mod(atan(p.x, p.y) + PI / 8.0, PI / 4.0) - PI / 8.0;
		float long_ray = step(0.5, fract(floor((atan(p.x, p.y) + PI / 8.0) / (PI / 4.0)) * 0.5 + 0.25));
		return min(mix(0.90, 0.56, long_ray) - r * (cos(a) + abs(sin(a)) * 3.1), r - 0.10);
	}
	float lids = 0.95 - length(vec2(p.x, abs(p.y) + 0.62));
	float eye = min(lids, 0.10 - min(abs(lids - 0.10), 0.10));
	return max(min(lids, 0.095 - abs(lids - 0.05)), min(0.24 - r, max(0.24 - r - 0.10, r - 0.09)));
}

void fragment() {
	float to_edge = min(SIZE.x * 0.5 - abs(at.x), (SIZE.y - 0.26 * (1.0 - abs(at.x) / (SIZE.x * 0.5)) - at.y) * 0.9);
	float w = fwidth(at.y) + 1e-4;
	float part = 0.0;
	if (division == 1) { part = smoothstep(-w, w, at.x); }
	if (division == 2) { part = smoothstep(w, -w, abs(at.y - 1.18 - (abs(at.x) - 0.2) * 0.7) - 0.10); }
	if (division == 3) { part = smoothstep(w, -w, abs(at.y - 0.95 - at.x * 1.5) - 0.17); }
	if (division == 4) { part = smoothstep(w, -w, abs(at.y - 1.36) - 0.10); }
	vec3 other = division == 1 ? to_light(field) * 0.42 : mix(to_light(field) * 0.4, to_light(second), 0.72);
	vec3 col = mix(to_light(field), other, part);
	// The emblem lies on a round shield, so that it is clear on every field.
	vec2 p = vec2(at.x, 0.72 - at.y) / 0.27;
	float disc = smoothstep(-w * 4.0, w * 4.0, 1.16 - length(p));
	float ring = smoothstep(-w * 4.0, w * 4.0, 0.055 - abs(length(p) - 1.16));
	vec3 gold = vec3(0.70, 0.42, 0.10);
	col = mix(col, to_light(field) * 0.30, disc);
	float ink = smoothstep(-w * 3.7, w * 3.7, device(p));
	vec3 thread = mix(gold, to_light(second), 0.35);
	col = mix(col, max(thread, vec3(0.18)), max(ink * disc, ring));
	float hem = smoothstep(w, -w, abs(to_edge - 0.040) - 0.010) + smoothstep(0.012 + w, 0.012 - w, to_edge) + smoothstep(w, -w, abs(at.y - 0.07) - 0.008);
	hem = clamp(hem, 0.0, 1.0);
	col = mix(col, gold, hem);
	float weave = 0.90 + 0.10 * sin(at.x * 1500.0) * sin(at.y * 1500.0) * clamp(0.0012 / w, 0.0, 1.0);
	weave *= 0.93 + 0.07 * sin(at.x * 19.0 + sin(at.y * 7.0) * 2.0);
	ALBEDO = col * weave * (1.0 - 0.55 * deep);
	float metal = max(max(hem, ring), ink * disc);
	ROUGHNESS = mix(0.92, 0.5, metal);
	METALLIC = metal * 0.35;
	EMISSION = to_screen(col * mix(0.05, 0.12, metal) * (1.0 - 0.55 * deep));
	if (!FRONT_FACING) { NORMAL = -NORMAL; ALBEDO = to_light(field) * 0.3; }
	ALBEDO = to_screen(ALBEDO);
}
