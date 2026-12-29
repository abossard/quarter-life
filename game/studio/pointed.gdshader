shader_type spatial;
// Laid over a placed thing that the mouse or the list points at: the lantern's light runs along its edges.
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

uniform vec3 tint : source_color = vec3(1.0, 0.62, 0.22);
uniform float still = 0.0;
varying float height;

void vertex() {
	height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.6);
	float rows = 0.5 + 0.5 * sin(height * 150.0 - TIME * 4.0 * (1.0 - still));
	ALBEDO = tint;
	ALPHA = clamp(edge * 0.95 + rows * 0.14 + 0.06, 0.0, 1.0);
}
