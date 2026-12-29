shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://core/plain.gdshaderinc"
// A candle flame that always faces the eye.
uniform float seed = 0.0;
uniform float nervous = 0.0;      // 1: it gutters, as at the end of a candle

void vertex() {
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 to = normalize(CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz);
	vec3 side = normalize(cross(up, to));
	float bend = (sin(TIME * 5.1 + seed) + 0.5 * sin(TIME * 13.0 + seed * 2.0)) * 0.12 * (1.0 - UV.y) * (1.0 - UV.y);
	bend += nervous * (sin(TIME * 23.0 + seed) + sin(TIME * 37.0)) * 0.22 * (1.0 - UV.y);
	float s = length(MODEL_MATRIX[1].xyz) * (1.0 - nervous * 0.35 * (0.5 + 0.5 * sin(TIME * 11.0 + seed) * sin(TIME * 17.3)));
	vec3 p = MODEL_MATRIX[3].xyz + (side * (VERTEX.x + bend * 0.03) + up * VERTEX.y) * s;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}

void fragment() {
	vec2 p = vec2((UV.x - 0.5) * 2.0, 1.0 - UV.y);
	float width = 0.62 * sqrt(max(p.y, 0.0)) * pow(max(1.0 - p.y, 0.0), 0.7) * (1.05 + 0.08 * sin(TIME * 9.0 + seed));
	float body = smoothstep(width, width * 0.35, abs(p.x)) * step(0.0, p.y);
	float core = smoothstep(width * 0.7, 0.0, abs(p.x)) * smoothstep(0.75, 0.15, p.y) * smoothstep(0.0, 0.18, p.y);
	vec3 col = mix(vec3(1.0, 0.30, 0.05), vec3(1.0, 0.72, 0.32), core) * (0.7 + 2.6 * core);
	col += vec3(0.05, 0.12, 0.6) * smoothstep(0.16, 0.0, p.y) * body;
	// It covers a little of what is behind it, or it would not be seen before a white wall.
	ALPHA = body * 0.7;
	vec3 light = col * body + vec3(1.0, 0.45, 0.12) * 0.10 * smoothstep(1.0, 0.0, length(vec2(p.x, (p.y - 0.4) * 1.6)));
	ALBEDO = mix(added(light, FRAGCOORD.xy), to_screen(light), ALPHA);
}
