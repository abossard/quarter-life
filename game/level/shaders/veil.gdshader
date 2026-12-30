shader_type spatial;
// A room in its open door, seen from so far away that the room itself is not drawn: a box with lamps under the ceiling, a lit board
// at its end, and desks with screens. It moves as a room does when one goes past. Only for browsers.
render_mode unshaded, blend_mix, shadows_disabled;
#include "res://core/plain.gdshaderinc"

uniform vec3 shine : source_color = vec3(0.4, 0.3, 0.2);     // of the air in the room
uniform vec3 accent : source_color = vec3(0.3, 0.5, 0.8);    // of its board and screens
uniform float thick = 1.0;
const vec3 ROOM = vec3(6.5, 4.2, 13.0);                      // half its width, its height, its length
varying vec3 at;
varying vec3 from;

void vertex() {
	at = VERTEX + vec3(0.0, 1.5, 0.0);
	from = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz + vec3(0.0, 1.5, 0.0);
}

float inside(vec2 p, vec2 half_size, float edge) {
	vec2 d = smoothstep(half_size + edge, half_size - edge, abs(p));
	return d.x * d.y;
}

void fragment() {
	vec3 air = to_light(shine);
	vec3 own = to_light(accent);
	vec3 d = normalize(at - from);
	vec3 to = vec3((sign(d.x) * ROOM.x - at.x) / (abs(d.x) < 0.0001 ? 0.0001 : d.x), ((d.y > 0.0 ? ROOM.y : 0.0) - at.y) / (abs(d.y) < 0.0001 ? 0.0001 : d.y), (-ROOM.z - at.z) / min(d.z, -0.0001));
	float t = min(to.x, min(to.y, to.z));
	vec3 hit = at + d * t;
	// Two rows of lamps, and what they light below.
	vec2 lamp = vec2(abs(hit.x) - 2.7, mod(hit.z, 3.2) - 1.6);
	vec3 c;
	if (t == to.z) {
		vec2 board = hit.xy - vec2(0.0, 2.3);
		float lines = 0.6 + 0.4 * smoothstep(0.2, 0.35, abs(fract(board.y * 2.6) - 0.5)) * step(0.2, fract(sin(floor(board.y * 2.6) * 7.3) * 43.0 + board.x * 0.31));
		c = air * 0.07 + own * (0.02 + 0.42 * inside(board, vec2(2.3, 0.95), 0.06) * lines);
		c += air * 0.10 * exp(-0.5 * dot(board, board));
	} else if (t == to.y) {
		c = d.y > 0.0 ? air * 0.05 + vec3(1.0, 0.86, 0.66) * 1.3 * smoothstep(0.42, 0.20, length(lamp)) : air * (0.06 + 0.24 * exp(-0.9 * dot(lamp, lamp))) + own * 0.10 * smoothstep(-7.0, -13.0, hit.z);
	} else {
		c = air * (0.07 + 0.16 * smoothstep(0.0, 3.4, hit.y));
	}
	for (float z = -9.0; z < 0.0; z += 4.5) {
		float s = (z - at.z) / min(d.z, -0.0001);
		vec3 p = at + d * s;
		p.x = abs(p.x) - 2.6;
		if (s < t) {
			c = mix(c, air * 0.03, inside(p.xy - vec2(0.0, 0.37), vec2(0.95, 0.38), 0.03));
			c = mix(c, mix(own, vec3(0.7, 0.9, 1.0), 0.3) * 0.32, inside(p.xy - vec2(0.0, 1.06), vec2(0.30, 0.21), 0.03));
		}
	}
	ALBEDO = to_screen(c);
	ALPHA = thick;
}
