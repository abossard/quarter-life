shader_type spatial;
#include "res://core/plain.gdshaderinc"
// Push pins: INSTANCE_CUSTOM is their colour.
varying flat vec3 tint;

void vertex() { tint = INSTANCE_CUSTOM.rgb; }

void fragment() {
	ALBEDO = to_screen(mix(tint, vec3(1.0), 0.06) * (0.4 + 0.6 * COLOR.r));
	ROUGHNESS = 0.24;
	EMISSION = to_screen(tint * 0.05);
}
