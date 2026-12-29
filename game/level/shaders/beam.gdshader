shader_type spatial;
// The containment beam: soft at the edge, with threads that climb. Only its far half is drawn, so that it stays behind what turns in it.
render_mode unshaded, blend_add, cull_front, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://core/plain.gdshaderinc"

uniform vec3 color : source_color = vec3(0.35, 0.8, 1.0);
uniform float energy = 1.0;
uniform float speed = 1.0;
uniform float top = 30.0;
uniform float edge_power = 3.0;
uniform sampler2D macro_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
varying vec3 pos;
varying vec3 wpos;

void vertex() {
	pos = VERTEX;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Bright where the eye looks through the middle of the column.
	vec3 v = normalize(VIEW);
	float face = abs(dot(normalize(NORMAL), v));
	float body = pow(face, edge_power);
	float a = atan(pos.x, pos.z) / 6.2832;
	float t1 = texture(macro_tex, vec2(a * 2.0 + TIME * 0.02, pos.y * 0.045 - TIME * 0.16 * speed)).r;
	float t2 = texture(macro_tex, vec2(a * 5.0 - TIME * 0.05, pos.y * 0.11 - TIME * 0.42 * speed)).r;
	float threads = smoothstep(0.45, 0.8, t1) * 0.8 + smoothstep(0.55, 0.85, t2) * 0.7;
	float fade = smoothstep(top, top * 0.55, pos.y) * smoothstep(-0.2, 0.6, pos.y);
	// Stands back when the camera is inside or right next to it.
	float near = smoothstep(0.6, 3.0, length(wpos - CAMERA_POSITION_WORLD));
	ALBEDO = added(to_light(color) * energy * body * (0.35 + threads) * fade * near, FRAGCOORD.xy);
}
