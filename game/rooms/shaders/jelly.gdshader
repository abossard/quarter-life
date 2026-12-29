shader_type spatial;
// The thing in the big tank. UV.y runs from the crown (0) to the ends of the arms (1); `arm` is 1 on the arms.
render_mode blend_mix, cull_disabled, depth_draw_opaque, shadows_disabled;
#include "res://core/plain.gdshaderinc"

uniform float phase = 0.0;
uniform vec3 color : source_color = vec3(0.75, 1.0, 0.45);
uniform vec3 inner : source_color = vec3(1.0, 0.45, 0.75);
uniform float glow = 1.0;
varying float along;
varying float arm;

void vertex() {
	along = COLOR.r;
	arm = COLOR.g;
	float beat = sin(phase * 2.2);
	float squeeze = 1.0 + 0.09 * beat * (1.0 - arm) * smoothstep(0.1, 1.0, along);
	VERTEX.xz *= squeeze;
	VERTEX.y *= 1.0 - 0.05 * beat * (1.0 - arm);
	float a = COLOR.b * TAU;
	float w = arm * along;
	VERTEX.x += w * 0.16 * sin(along * 5.0 - phase * 1.7 + a);
	VERTEX.z += w * 0.16 * cos(along * 4.3 - phase * 1.5 + a * 1.7);
	VERTEX.xz *= 1.0 - w * 0.25 + w * 0.1 * beat;
}

void fragment() {
	float edge = pow(1.0 - abs(dot(NORMAL, VIEW)), 1.5);
	float pulse = 0.5 + 0.5 * sin(along * 14.0 - phase * 4.0);
	vec3 c = mix(to_light(inner), to_light(color), clamp(edge + along * 0.6, 0.0, 1.0));
	ALBEDO = to_screen(c * 0.25);
	EMISSION = to_screen(c * glow * (0.35 + edge * 1.3 + arm * pulse * 0.8));
	ALPHA = clamp(0.38 + edge * 0.6 + arm * 0.3, 0.0, 0.95);
	ROUGHNESS = 0.2;
}
