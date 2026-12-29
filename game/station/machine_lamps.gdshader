shader_type spatial;
#include "res://core/plain.gdshaderinc"
// A field of little lamps that count something. They stop where they are when the machine stops.

uniform vec2 count = vec2(9.0, 8.0);
uniform float phase = 0.0;
uniform float run = 0.0;
uniform float seed = 0.0;
uniform vec3 colour : source_color = vec3(1.0, 0.55, 0.14);

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 g = UV * count;
	vec2 c = floor(g);
	float d = length(fract(g) - 0.5);
	float rate = 0.4 + 5.0 * hash(c + seed);
	float bit = step(0.5, hash(c + floor(phase * rate) * 0.37 + seed));
	// The lowest row is a chaser, so that one sees at a glance that it lives.
	if (c.y > count.y - 1.5) { bit = step(abs(c.x - mod(floor(phase * 7.0), count.x)), 0.5); }
	float px = fwidth(g.x);
	float dome = 1.0 - smoothstep(0.27, 0.27 + max(0.06, px), d);
	float ring = smoothstep(0.27, 0.31, d) * (1.0 - smoothstep(0.36, 0.42, d));
	vec3 tint = c.x > count.x - 2.5 ? vec3(0.2, 1.0, 0.45) : (mod(c.y, 4.0) < 0.5 ? vec3(1.0, 0.12, 0.06) : to_light(colour));
	ALBEDO = to_screen(mix(vec3(0.012), tint * 0.16, dome) + ring * 0.25);
	METALLIC = ring * 0.8;
	ROUGHNESS = 0.3;
	EMISSION = to_screen(tint * dome * bit * (0.10 + 3.4 * run) * (1.2 - d * 1.6) + tint * bit * run * 0.10 * smoothstep(0.75, 0.0, d));
}
