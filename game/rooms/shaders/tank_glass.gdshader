shader_type spatial;
// The near wall of a tank: clear in the middle, deeper at the silhouette, with a hint of what is inside.
render_mode blend_mix, depth_draw_never, cull_back, specular_schlick_ggx;
#include "res://core/plain.gdshaderinc"

uniform vec3 color : source_color = vec3(0.45, 1.0, 0.2);
uniform float glow = 1.0;

void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	ALBEDO = to_screen(mix(vec3(0.6, 0.8, 0.75), to_light(color), 0.4) * 0.2);
	EMISSION = to_screen(to_light(color) * glow * (0.04 + edge * 0.22));
	ALPHA = clamp(0.10 + edge * 0.7, 0.0, 0.85);
	ROUGHNESS = 0.04;
	SPECULAR = 0.8;
}
