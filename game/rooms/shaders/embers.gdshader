shader_type spatial;
#include "res://core/plain.gdshaderinc"
// A bed of coals: dark crust, glowing cracks that breathe.
uniform float heat = 0.8;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 345.45));
	p += dot(p, p + 34.345);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 g = UV * 14.0;
	vec2 cell = floor(g);
	float d1 = 8.0;
	float d2 = 8.0;
	float id = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = cell + vec2(float(x), float(y));
			vec2 q = c + vec2(hash(c), hash(c + 17.0)) - g;
			float d = dot(q, q);
			if (d < d1) {
				d2 = d1;
				d1 = d;
				id = hash(c + 5.0);
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	float crack = 1.0 - smoothstep(0.0, 0.2, sqrt(d2) - sqrt(d1));
	float breathe = 0.6 + 0.4 * sin(TIME * (0.7 + id) + id * 40.0);
	float glow = (crack * 0.75 + step(0.62, id) * 0.4 * breathe) * heat;
	ALBEDO = to_screen(mix(vec3(0.03, 0.022, 0.018), vec3(0.14, 0.12, 0.11), step(0.8, id) * 0.5));
	EMISSION = to_screen(mix(vec3(0.8, 0.04, 0.0), vec3(1.0, 0.33, 0.05), min(glow, 1.0)) * glow * 0.95);
	ROUGHNESS = 0.95;
}
