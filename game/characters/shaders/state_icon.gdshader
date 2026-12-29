shader_type spatial;
// A small sign for each agent state, drawn from distances so that it stays sharp.
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
#include "res://core/plain.gdshaderinc"

uniform int kind = 2;
uniform vec4 color : source_color = vec4(1.0);
uniform float alpha = 1.0;

void vertex() {
	mat4 turn = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	float size = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * turn * mat4(vec4(size, 0, 0, 0), vec4(0, size, 0, 0), vec4(0, 0, size, 0), vec4(0, 0, 0, 1));
}

float line(vec2 p, vec2 a, vec2 b) {
	vec2 d = b - a;
	return length(p - a - d * clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0));
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * vec2(1.0, -1.0) * 1.25;
	float ring = abs(length(p) - 0.92) - 0.055;
	float d = 9.0;
	float thick = 0.085;
	if (kind == 0) {            // working: three dots that light up in turn
		float t = mod(TIME * 2.2, 4.0);
		for (int i = 0; i < 3; i++) {
			d = min(d, length(p - vec2(float(i - 1) * 0.42, 0.0)) - (t > float(i) + 0.5 ? 0.15 : 0.075));
		}
		thick = 0.0;
	} else if (kind == 1) {     // needs you: !
		d = min(line(p, vec2(0.0, 0.48), vec2(0.0, -0.06)) - 0.03, length(p - vec2(0.0, -0.44)) - 0.035);
	} else if (kind == 2) {     // idle: a cup
		d = min(min(line(p, vec2(-0.32, 0.22), vec2(-0.24, -0.34)), line(p, vec2(-0.24, -0.34), vec2(0.14, -0.34))), line(p, vec2(0.14, -0.34), vec2(0.22, 0.22)));
		d = min(d, line(p, vec2(-0.32, 0.22), vec2(0.22, 0.22)));
		d = min(d, abs(length(p - vec2(0.27, -0.03)) - 0.15));
		d = min(d, line(p, vec2(-0.05, 0.40), vec2(-0.05, 0.54)));
		thick = 0.055;
	} else if (kind == 3) {     // done: a tick
		d = min(line(p, vec2(-0.40, 0.0), vec2(-0.10, -0.32)), line(p, vec2(-0.10, -0.32), vec2(0.44, 0.36)));
	} else if (kind == 4) {     // error: a cross
		d = min(line(p, vec2(-0.33, -0.33), vec2(0.33, 0.33)), line(p, vec2(-0.33, 0.33), vec2(0.33, -0.33)));
	} else if (kind == 5) {     // limit: an hourglass
		vec2 q = abs(p);
		d = min(line(q, vec2(0.0, 0.46), vec2(0.34, 0.46)), line(q, vec2(0.30, 0.44), vec2(0.03, 0.0)));
		thick = 0.06;
	} else if (kind == 7) {     // asleep: a Z, and a small one that floats off
		float t = fract(TIME * 0.22);
		vec2 q = p - vec2(-0.12, -0.12);
		d = min(min(line(q, vec2(-0.26, 0.28), vec2(0.26, 0.28)), line(q, vec2(0.26, 0.28), vec2(-0.26, -0.28))), line(q, vec2(-0.26, -0.28), vec2(0.26, -0.28)));
		q = (p - vec2(0.40, 0.26 + 0.24 * t)) * 2.3;
		float small = min(min(line(q, vec2(-0.26, 0.28), vec2(0.26, 0.28)), line(q, vec2(0.26, 0.28), vec2(-0.26, -0.28))), line(q, vec2(-0.26, -0.28), vec2(0.26, -0.28)));
		d = min(d, small / 2.3 + 0.03 + 0.10 * smoothstep(0.75, 1.0, t) + 0.10 * (1.0 - smoothstep(0.0, 0.2, t)));
	} else {                    // unknown: ?
		d = max(abs(length(p - vec2(0.0, 0.20)) - 0.25), -max(-p.x + 0.0, 0.14 - p.y) * 1.0);
		d = min(d, min(line(p, vec2(0.0, -0.05), vec2(0.0, -0.16)), length(p - vec2(0.0, -0.46)) - 0.02));
		thick = 0.07;
	}
	float aa = fwidth(p.x) * 1.2;
	float sign_mask = 1.0 - smoothstep(-aa, aa, d - thick);
	float ring_mask = 1.0 - smoothstep(-aa, aa, ring);
	float back = 1.0 - smoothstep(-aa, aa, length(p) - 0.95);
	float lit = max(sign_mask, ring_mask);
	ALBEDO = to_screen(mix(vec3(0.015, 0.02, 0.03), to_light(color).rgb * 1.5, lit));
	ALPHA = max(lit, back * 0.62) * alpha;
}
