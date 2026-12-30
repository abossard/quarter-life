shader_type spatial;
// The light of a room in its open door, seen from so far away that the room itself is not drawn. Only for browsers.
render_mode unshaded, blend_mix, shadows_disabled;
#include "res://core/plain.gdshaderinc"

uniform vec3 shine : source_color = vec3(0.4, 0.3, 0.2);
uniform float thick = 1.0;

void fragment() {
	vec2 off = (UV - vec2(0.5, 0.42)) * vec2(1.0, 1.5);
	float lamp = exp(-3.2 * dot(off, off));
	float ground = smoothstep(0.80, 1.0, UV.y) * 0.06;
	ALBEDO = to_screen(to_light(shine) * (0.03 + 0.2 * lamp + ground));
	ALPHA = thick;
}
