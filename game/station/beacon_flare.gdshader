shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The bloom that an eye sees round a lamp. It shrinks less than the lamp does, so a state reads from across a hall.

uniform vec3 colour : source_color = vec3(1.0, 0.6, 0.1);
uniform float energy = 0.0;

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	float away = distance(centre, CAMERA_POSITION_WORLD);
	float size = 0.17 + 0.022 * away;
	vec3 towards = normalize(CAMERA_POSITION_WORLD - centre) * 0.09;
	vec3 spot = centre + towards + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * size;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(spot, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float soft = pow(max(1.0 - r, 0.0), 2.6);
	float streak = pow(max(1.0 - abs(p.x), 0.0), 3.0) * exp(-abs(p.y) * 34.0);
	ALBEDO = colour * colour * (soft * 0.55 + streak * 0.35) * energy;
}
