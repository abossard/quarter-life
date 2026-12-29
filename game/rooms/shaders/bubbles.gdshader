shader_type spatial;
// Rising bubbles in a MultiMesh of unit spheres. INSTANCE_CUSTOM: x start, y speed, z drift, w size. The instance's own
// transform puts the foot of the column at its origin and scales y to its height.
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://core/plain.gdshaderinc"

uniform float phase = 0.0;
uniform vec3 color : source_color = vec3(0.8, 1.0, 0.6);
varying float fade;

void vertex() {
	float t = fract(INSTANCE_CUSTOM.x + phase * INSTANCE_CUSTOM.y);
	float height = length(MODEL_MATRIX[1].xyz);
	float size = INSTANCE_CUSTOM.w * (0.6 + 0.8 * t);
	vec3 wobble = vec3(sin(t * 21.0 + INSTANCE_CUSTOM.z * 40.0), 0.0, cos(t * 17.0 + INSTANCE_CUSTOM.z * 60.0)) * 0.035;
	vec3 foot = MODEL_MATRIX[3].xyz + vec3(0.0, t * height, 0.0) + wobble;
	fade = smoothstep(0.0, 0.08, t) * smoothstep(1.0, 0.95, t);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(size, 0.0, 0.0, 0.0), vec4(0.0, size, 0.0, 0.0), vec4(0.0, 0.0, size, 0.0), vec4(foot, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(VIEW_MATRIX);
}

void fragment() {
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float glint = pow(clamp(dot(NORMAL, normalize(vec3(-0.4, 0.6, 0.7))), 0.0, 1.0), 24.0);
	ALBEDO = added(to_light(color) * (pow(edge, 1.6) * 0.9 + 0.08 + glint * 2.0) * fade, FRAGCOORD.xy);
}
