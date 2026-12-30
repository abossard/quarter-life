shader_type spatial;
// A room in its open door, seen from so far away that the room itself is not drawn: something that shines at its end, and
// the dark shapes of desks before it, each with a lamp. All edges are soft, because from there nobody could say what a
// hard one is. It moves as a room does when one goes past. Only for browsers.
render_mode unshaded, blend_mix, shadows_disabled;
#include "res://core/plain.gdshaderinc"

uniform vec3 shine : source_color = vec3(1.0, 0.65, 0.35);   // of what stands at the end of the room
uniform vec3 lamps : source_color = vec3(1.0, 0.8, 0.55);
uniform vec3 accent : source_color = vec3(0.3, 0.5, 0.8);    // of the way to it
uniform float thick = 1.0;
const vec3 ROOM = vec3(6.3, 4.6, 13.0);                      // half its width, its height, its length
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
	vec3 fire = to_light(shine);
	vec3 warm = to_light(lamps);
	vec3 d = normalize(at - from);
	vec3 to = vec3((sign(d.x) * ROOM.x - at.x) / (abs(d.x) < 0.0001 ? 0.0001 : d.x), ((d.y > 0.0 ? ROOM.y : 0.0) - at.y) / (abs(d.y) < 0.0001 ? 0.0001 : d.y), (-ROOM.z - at.z) / min(d.z, -0.0001));
	float t = min(to.x, min(to.y, to.z));
	vec3 hit = at + d * t;
	// What the fire lights, and a little from everywhere.
	vec3 far = hit - vec3(0.0, 1.7, 1.2 - ROOM.z);
	vec3 c = fire * 0.42 / (1.0 + 0.3 * dot(far, far)) + warm * 0.03;
	if (t == to.y && d.y < 0.0) {
		c += to_light(accent) * 0.02 * smoothstep(1.2, 0.7, abs(hit.x));
	}
	// Walls, floor and ceiling meet in the dark.
	vec3 room = vec3(ROOM.x - abs(hit.x), min(hit.y, ROOM.y - hit.y), hit.z + ROOM.z);
	float corner = min(max(room.x, room.y), min(max(room.y, room.z), max(room.x, room.z)));
	c *= 0.35 + 0.65 * smoothstep(0.0, 1.6, corner);
	// The thing itself, before the wall at the end.
	vec2 core = at.xy + d.xy * ((1.2 - ROOM.z - at.z) / min(d.z, -0.0001)) - vec2(0.0, 1.7);
	core.x *= 1.25;
	c += fire * (1.5 * exp(-2.4 * dot(core, core)) + 0.22 * exp(-0.3 * dot(core, core)));
	// Desks, each with its lamp and what that lights on the wall behind it.
	for (float z = -10.0; z < 0.0; z += 3.6) {
		float s = (z - at.z) / min(d.z, -0.0001);
		vec3 p = at + d * s;
		c *= 1.0 - 0.7 * step(s, t) * inside(vec2(abs(p.x) - 2.8, p.y - 0.4), vec2(0.9, 0.42), 0.22);
		for (float side = -2.8; side < 3.0; side += 5.6) {
			vec3 to_lamp = vec3(side, 1.25, z) - at;
			float along = dot(to_lamp, d);
			float off = dot(to_lamp, to_lamp) - along * along;
			vec3 lit = hit - vec3(side, 1.25, z);
			c += warm * (0.9 * exp(-30.0 * off) + 0.10 * exp(-2.0 * off) + 0.13 / (1.0 + 0.9 * dot(lit, lit)));
		}
	}
	ALBEDO = to_screen(c);
	ALPHA = thick;
}
