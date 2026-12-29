shader_type spatial;
// A tall window with the moon behind it: leaded panes, some of them coloured, with clouds that move past.
render_mode unshaded, cull_disabled;
#include "res://core/plain.gdshaderinc"

uniform vec3 sky : source_color = vec3(0.30, 0.47, 0.80);
uniform vec3 accent : source_color = vec3(1.0, 0.45, 0.12);
uniform float energy = 1.6;
uniform float pane = 0.24;
uniform sampler2D macro_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
varying vec3 pos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5);
}

void vertex() {
	pos = VERTEX;
}

void fragment() {
	// Diamond panes, turned by 45 degrees.
	vec2 q = vec2(pos.x + pos.y * 0.72, pos.y * 0.72 - pos.x) / pane;
	vec2 cell = floor(q);
	vec2 f = abs(fract(q) - 0.5);
	float edge = max(f.x, f.y);
	float aa = fwidth(q.x) + fwidth(q.y);
	float lead = smoothstep(0.455 - aa, 0.47, edge) * clamp(1.4 - aa * 1.2, 0.0, 1.0);
	float h = hash(cell);
	float cloud = texture(macro_tex, vec2(pos.x * 0.05 + TIME * 0.004, pos.y * 0.06)).r;
	vec3 c = to_light(sky) * (0.55 + 0.9 * cloud) * (0.75 + 0.5 * h);
	c = mix(c, to_light(accent) * (0.6 + 0.6 * cloud), step(0.93, h) * 0.9);
	c = mix(c, vec3(0.75, 0.85, 1.0) * (0.5 + cloud), step(h, 0.06) * 0.6);
	// Brighter at the top, where the moon stands.
	c *= 0.45 + 0.17 * clamp(pos.y, 0.0, 6.0);
	ALBEDO = to_screen(c * energy * (1.0 - lead * 0.96));
}
