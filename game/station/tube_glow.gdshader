shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://core/plain.gdshaderinc"
// Warm light out of the mouth of a voice pipe, and a little of it round the rim.
uniform float energy = 1.0;

void fragment() {
	float r = length(UV - 0.5) * 0.15;
	float mouth = smoothstep(0.034, 0.012, r);
	float air = exp(-max(r - 0.03, 0.0) * 62.0) * 0.14 * smoothstep(0.075, 0.05, r);
	ALBEDO = added((vec3(1.0, 0.46, 0.10) * mouth * (0.35 + 1.5 * exp(-r * 90.0)) + vec3(1.0, 0.42, 0.10) * air) * energy, FRAGCOORD.xy);
}
