shader_type spatial;
#include "res://core/plain.gdshaderinc"
// A glowing surface seen from above: a simmering pot or a puddle.
uniform vec3 color : source_color = vec3(0.45, 1.0, 0.2);
uniform float phase = 0.0;
uniform float glow = 1.0;
varying vec3 at;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 345.45));
	p += dot(p, p + 34.345);
	return fract(p.x * p.y);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 g = at.xz * 9.0 + vec2(sin(phase * 0.4), cos(phase * 0.3)) * 0.6;
	vec2 cell = floor(g);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = cell + vec2(float(x), float(y));
			vec2 q = c + 0.5 + 0.4 * sin(phase * 0.9 + TAU * vec2(hash(c), hash(c + 9.0))) - g;
			float d = length(q);
			if (d < d1) {
				d2 = d1;
				d1 = d;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	float foam = 1.0 - smoothstep(0.0, 0.12, d2 - d1);
	ALBEDO = to_screen(to_light(color) * 0.2);
	EMISSION = to_screen(to_light(color) * glow * (0.45 + 0.35 * smoothstep(0.7, 0.0, d1) + foam * 0.9));
	ROUGHNESS = 0.08;
	NORMAL_MAP = vec3(0.5 + 0.2 * sin(d1 * 9.0), 0.5 + 0.2 * cos(d1 * 9.0), 1.0);
}
