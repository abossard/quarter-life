shader_type spatial;
// The place on the floor or wall that a thing will take: a frame with corner marks, and stripes inside when it cannot be there.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 tint : source_color = vec3(0.35, 1.0, 0.75);
uniform float wrong = 0.0;
uniform vec2 size = vec2(1.0);

void fragment() {
	vec2 m = UV * size;
	vec2 d = min(m, size - m);
	float line = 1.0 - smoothstep(0.012, 0.018, min(d.x, d.y));
	float corner = (1.0 - smoothstep(0.03, 0.036, min(d.x, d.y))) * step(max(d.x, d.y), min(0.22, min(size.x, size.y) * 0.4));
	float stripes = smoothstep(0.45, 0.55, abs(fract((m.x + m.y) * 6.0) - 0.5) * 2.0);
	// The front has a double line, so that one sees which way it looks.
	float front = (1.0 - smoothstep(0.012, 0.018, abs(size.y - m.y - 0.06))) * step(size.x * 0.25, m.x) * step(m.x, size.x * 0.75);
	ALBEDO = tint;
	ALPHA = clamp(max(line * 0.55, max(corner, front * 0.8)) + mix(0.10, stripes * 0.42, wrong), 0.0, 1.0);
}
