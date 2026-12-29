shader_type spatial;
// Woven strap in the colour of the harness: lanyard, armband, bands of the headgear. UV.x runs across, UV.y along.
render_mode specular_schlick_ggx, cull_disabled;
#include "res://core/plain.gdshaderinc"

uniform vec3 paint : source_color = vec3(0.85, 0.47, 0.34);
uniform vec3 edge : source_color = vec3(0.02);
uniform float edge_width = 0.13;
uniform float pitch = 7.0;              // the print repeats after this many widths
uniform float along = 1.0;              // how many widths one step of UV.y is
uniform bool band = false;              // an armband: UV.x runs round the arm, and a sign is printed on the outside

float cover(float d) {
	return clamp(0.5 - d / max(fwidth(d), 0.0001), 0.0, 1.0);
}

void fragment() {
	vec2 p = band ? vec2(UV.y, UV.x) : vec2(UV.x, UV.y * along);
	vec3 c = to_light(paint);
	float rim = min(p.x, 1.0 - p.x);
	c = mix(c, to_light(edge), cover(rim - edge_width));
	vec3 ink = dot(to_light(paint), vec3(0.3, 0.6, 0.1)) > 0.12 ? vec3(0.02) : vec3(0.75, 0.68, 0.55);
	if (band) {
		// A ring with a quarter in it, on the outer side of the arm.
		vec2 q = vec2((p.y - 0.25) * 4.3, p.x - 0.5);
		float r = length(q);
		float quarter = max(r - 0.17, max(-q.x, q.y));
		c = mix(c, ink, cover(min(abs(r - 0.25) - 0.026, quarter)) * step(rim, 1.0));
	} else {
		// Two slanting ticks, then plain cloth.
		float t = mod(p.y + p.x * 0.8, pitch);
		c = mix(c, ink, (cover(abs(t - 1.0) - 0.16) + cover(abs(t - 1.7) - 0.16)) * step(edge_width, rim));
	}
	float near = 1.0 - smoothstep(0.02, 0.5, fwidth(p.y * 6.0));
	float weave = sin(p.x * 60.0) * sin(p.y * (band ? 700.0 : 40.0));
	ALBEDO = to_screen(c * (0.88 + 0.12 * weave * near));
	ROUGHNESS = 0.82;
	SPECULAR = 0.3;
	NORMAL_MAP = vec3(0.5 + 0.09 * weave * near, 0.5 + 0.09 * weave * near, 1.0);
}
