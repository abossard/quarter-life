shader_type spatial;
render_mode specular_schlick_ggx;
#include "res://core/plain.gdshaderinc"
// A flap behind the window of the name plate: the shape of the state over a coloured rule, lit from behind like a sign.
#include "state_glyph.gdshaderinc"

uniform vec3 colour : source_color = vec3(0.4);
uniform int shape = 0;
uniform float dim = 1.0;

void fragment() {
	vec2 at = (UV - 0.5) * vec2(0.150, 0.092);
	vec2 p = vec2(at.x, -at.y - 0.0145) / 0.0265;
	float inside = glyph(shape, p, 0.0);
	float w = max(fwidth(p.y), 0.015);
	float line = smoothstep(-w, w, inside);
	float split = smoothstep(0.0009, 0.0003, abs(at.y - 0.0145));
	float edge = smoothstep(0.0405, 0.0425, abs(at.y));
	ALBEDO = to_screen(mix(vec3(0.016, 0.015, 0.014), to_light(colour) * 0.5, max(line, edge)) * (1.0 - split * 0.8));
	ROUGHNESS = 0.55;
	EMISSION = to_screen(to_light(colour) * (line * 1.25 + edge * 0.6 + 0.018) * dim * (1.0 - split));
}
