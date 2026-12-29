shader_type spatial;
render_mode unshaded, shadows_disabled;
#include "res://core/plain.gdshaderinc"
// A small lamp: its colour is that of the instance, its light the alpha.
varying vec4 tint;
void vertex() { tint = COLOR; }
void fragment() {
	float rim = pow(clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.5);
	ALBEDO = to_screen(tint.rgb * (0.10 + tint.a * mix(0.9, 3.4, rim)) + vec3(0.015));
}
