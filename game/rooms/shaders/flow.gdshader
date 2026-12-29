shader_type spatial;
#include "res://core/plain.gdshaderinc"
// Glowing slugs of liquid that run through a glass pipe. u is metres along it.
uniform vec3 color : source_color = vec3(0.45, 1.0, 0.2);
uniform float phase = 0.0;
uniform float glow = 1.0;

void fragment() {
	float s = UV.x * 0.55 - phase * 0.35;
	float slug = smoothstep(0.12, 0.2, fract(s)) * smoothstep(0.72, 0.62, fract(s));
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	ALBEDO = to_screen(mix(vec3(0.05, 0.07, 0.06), to_light(color) * 0.3, slug));
	EMISSION = to_screen(to_light(color) * glow * slug * (1.3 + edge) + to_light(color) * edge * 0.12);
	ROUGHNESS = 0.08;
	SPECULAR = 0.7;
}
