shader_type spatial;
// Paint on stone or floor: letters, numbers and guide lines, rubbed off by thirty years of shoes.
render_mode cull_disabled, depth_draw_never;
#include "res://core/plain.gdshaderinc"

uniform vec3 paint : source_color = vec3(1.0, 0.45, 0.1);
uniform sampler2D macro_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float wear : hint_range(0.0, 1.0) = 0.45;
uniform float glow = 0.0;
uniform float alpha = 0.92;
varying vec3 pos;

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 a = vec2(pos.x + pos.z, pos.y + pos.z * 0.37 - pos.x * 0.21);
	float n = texture(macro_tex, a * 0.9).r * 0.6 + texture(macro_tex, a * 3.7).r * 0.4;
	float k = smoothstep(wear - 0.1, wear + 0.08, n);
	ALBEDO = to_screen(to_light(paint) * (0.7 + 0.3 * n));
	EMISSION = to_screen(to_light(paint) * glow * k);
	ROUGHNESS = 0.75;
	ALPHA = k * alpha;
}
