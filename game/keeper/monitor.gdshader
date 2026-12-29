shader_type spatial;
#include "res://core/plain.gdshaderinc"
// The tubes of the monitor wall: one large picture, of which every tube shows a cell.
uniform sampler2D picture : source_color, filter_linear, repeat_disable;
uniform float grid = 3.0;
instance uniform int cell = 0;
varying vec2 at;

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }

void vertex() {
	// The face is 0.47 by 0.355 round its own origin.
	at = vec2(VERTEX.x / 0.47 + 0.5, 0.5 - VERTEX.y / 0.355);
}

void fragment() {
	float n = float(cell);
	vec2 u = clamp(at, 0.0, 1.0);
	float row = floor(u.y * 144.0);
	float slip = step(0.996, hash(vec2(row * 0.07, floor(TIME * 7.0) + n))) * 0.02;
	vec2 cell_at = vec2(mod(n, grid), floor(n / grid));
	vec2 q = (cell_at + clamp(vec2(u.x + slip, u.y), vec2(0.004), vec2(0.996))) / grid;
	vec3 c = to_light(texture(picture, q)).rgb;
	c += to_light(texture(picture, q + vec2(0.0012, 0.0))).rgb * 0.35;
	float line = 0.78 + 0.22 * sin(u.y * 144.0 * 6.2832);
	float roll = 1.0 + 0.10 * smoothstep(0.08, 0.0, abs(fract(u.y - TIME * 0.09 - n * 0.31) - 0.5));
	float grain = 0.90 + 0.16 * hash(floor(u * vec2(192.0, 144.0)) + floor(TIME * 12.0) + n);
	vec2 e = abs(u - 0.5) * 2.0;
	float edge = smoothstep(1.02, 0.80, max(e.x, e.y)) * (1.0 - 0.35 * dot(e, e) * 0.5);
	ALBEDO = to_screen(vec3(0.012));
	ROUGHNESS = 0.10;
	SPECULAR = 0.6;
	EMISSION = to_screen((c * line * roll * grain + vec3(0.010, 0.016, 0.014)) * edge * 1.7);
}
