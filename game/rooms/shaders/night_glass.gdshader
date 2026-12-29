shader_type spatial;
// Leaded window with the night behind it. Opaque: there is nothing out there but the keep's outer wall.
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://core/plain.gdshaderinc"

uniform vec3 sky_low : source_color = vec3(0.10, 0.17, 0.32);
uniform vec3 sky_high : source_color = vec3(0.32, 0.48, 0.80);
uniform vec3 tint : source_color = vec3(1.0, 0.54, 0.12);
uniform float energy = 1.0;
uniform vec2 quarrel = vec2(0.17, 0.24);
uniform float border = 0.09;
uniform vec2 size = vec2(1.1, 2.4);

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 345.45));
	p += dot(p, p + 34.345);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 m = UV * size;
	vec2 g = vec2(m.x / quarrel.x + m.y / quarrel.y, m.x / quarrel.x - m.y / quarrel.y);
	vec2 cell = floor(g);
	vec2 f = abs(fract(g) - 0.5);
	float lead = smoothstep(0.455, 0.475, max(f.x, f.y));
	float r = hash(cell);
	vec2 to_edge = min(m, size - m);
	float rim = min(to_edge.x, to_edge.y);
	float in_border = 1.0 - step(border, rim);
	lead = mix(lead, smoothstep(0.012, 0.006, abs(rim - border)), max(in_border, step(rim, border + 0.012)));
	vec3 sky = mix(to_light(sky_low), to_light(sky_high), pow(1.0 - UV.y, 1.4) * (0.75 + 0.5 * r));
	vec3 pane = mix(sky, sky * to_light(tint) * 2.4, max(in_border * 0.85, step(0.965, r) * 0.7));
	ALBEDO = to_screen(mix(pane * 0.12, vec3(0.02), lead));
	EMISSION = to_screen(pane * energy * (1.0 - lead) * (0.8 + 0.4 * hash(cell + 7.0)));
	ROUGHNESS = mix(0.12 + r * 0.2, 0.6, lead);
	METALLIC = lead * 0.7;
	SPECULAR = 0.6;
	NORMAL_MAP = vec3(0.5 + (r - 0.5) * 0.16, 0.5 + (hash(cell + 3.0) - 0.5) * 0.16, 1.0);
}
