shader_type spatial;
// Fire on an upright card that turns to the camera.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://core/plain.gdshaderinc"

uniform sampler2D macro_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float energy = 3.0;
uniform float seed = 0.0;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 to_cam = normalize(vec3(CAMERA_POSITION_WORLD.x - origin.x, 0.0001, CAMERA_POSITION_WORLD.z - origin.z));
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), to_cam));
	float s = length(MODEL_MATRIX[1].xyz);
	vec3 world = origin + side * VERTEX.x * length(MODEL_MATRIX[0].xyz) + vec3(0.0, 1.0, 0.0) * VERTEX.y * s;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
}

void fragment() {
	vec2 uv = vec2(UV.x - 0.5, 1.0 - UV.y);
	float t = TIME * 0.9 + seed * 7.1;
	float n1 = texture(macro_tex, vec2(uv.x * 0.9 + seed, uv.y * 0.55 - t)).r - 0.5;
	float n2 = texture(macro_tex, vec2(uv.x * 2.3 - seed, uv.y * 1.4 - t * 1.7)).r - 0.5;
	uv.x += (n1 * 0.55 + n2 * 0.25) * uv.y;
	float width = 0.42 * pow(max(1.0 - uv.y, 0.0), 0.75) * smoothstep(-0.02, 0.16, uv.y);
	float d = abs(uv.x) / max(width, 0.001);
	float body = smoothstep(1.0, 0.15, d) * smoothstep(1.0, 0.55, uv.y + n1 * 0.5 + n2 * 0.35);
	vec3 c = mix(vec3(1.0, 0.16, 0.02), vec3(1.0, 0.72, 0.28), smoothstep(0.25, 0.95, body));
	ALBEDO = added(c * body * energy, FRAGCOORD.xy);
}
