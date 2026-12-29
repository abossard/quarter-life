shader_type spatial;
// Woven runner. UV is in metres (u along the runner); the border and the repeat follow from `size`.
render_mode cull_disabled;
#include "res://core/plain.gdshaderinc"

uniform vec2 size = vec2(10.0, 1.8);
uniform vec3 ground : source_color = vec3(0.25, 0.03, 0.04);
uniform vec3 figure : source_color = vec3(0.72, 0.5, 0.2);
uniform float wear = 0.5;
uniform sampler2D weave : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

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
	float e = fwidth(d) + 0.002;
	return 1.0 - smoothstep(w, w + e, abs(d));
}

void fragment() {
	vec2 m = vec2(UV.x, UV.y) * size;
	float rim = min(min(m.x, size.x - m.x), min(m.y, size.y - m.y));
	float pattern = max(line(rim - 0.07, 0.014), max(line(rim - 0.22, 0.02), line(rim - 0.265, 0.006)));
	// Running diamonds between the two border lines.
	float edge_pos = (rim == m.y || rim == size.y - m.y) ? m.x : m.y;
	vec2 e = vec2(fract(edge_pos / 0.16) - 0.5, (rim - 0.145) / 0.16);
	pattern = max(pattern, line(abs(e.x) + abs(e.y) - 0.28, 0.07) * step(0.08, rim) * step(rim, 0.2));
	// Large lozenges with a flower in the field.
	vec2 c = vec2(m.x / 0.9, (m.y - size.y * 0.5) / 0.9);
	vec2 q = fract(c + vec2(0.0, 0.5)) - 0.5;
	float lozenge = abs(q.x) + abs(q.y);
	float a = atan(q.y, q.x);
	float flower = length(q) - 0.13 - 0.045 * cos(a * 4.0);
	float field = max(line(lozenge - 0.47, 0.016), max(line(flower, 0.012), line(length(q) - 0.04, 0.02)));
	field = max(field, line(lozenge - 0.36, 0.006));
	pattern = max(pattern, field * step(0.3, rim));
	float dirt = noise(m * 1.7) * 0.6 + noise(m * 6.0) * 0.4;
	float path = smoothstep(0.55, 0.0, abs(m.y / size.y - 0.5)) * wear;
	vec3 col = mix(to_light(ground), to_light(figure), pattern * (0.85 - 0.45 * path * dirt));
	col *= mix(1.0, 0.55 + 0.5 * dirt, 0.55 + 0.45 * path);
	col = mix(col, vec3(dot(col, vec3(0.33))), path * 0.25);
	ALBEDO = to_screen(col * (0.92 + 0.16 * hash(floor(m * 260.0))));
	NORMAL_MAP = texture(weave, m * 1.6).rgb;
	NORMAL_MAP_DEPTH = 1.3;
	ROUGHNESS = 0.96;
	SPECULAR = 0.2;
}
