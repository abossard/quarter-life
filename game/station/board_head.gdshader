shader_type spatial;
#include "res://core/plain.gdshaderinc"
// The painted strip over the columns of the task board, with a mark for each: an empty box, a ring that runs, an eye glass, a tick.
#include "res://station/state_glyph.gdshaderinc"

void fragment() {
	float x = UV.x * 4.0;
	int column = int(floor(x));
	vec2 m = vec2(fract(x) * 0.65 - 0.105, (0.5 - UV.y) * 0.19);
	vec2 p = m / 0.052;
	float ink;
	if (column == 0) {
		float box = max(abs(p.x), abs(p.y));
		ink = 0.13 - abs(box - 0.62);
	} else if (column == 1) {
		ink = glyph(1, p, 0.6);
	} else if (column == 2) {
		ink = max(0.13 - abs(length(p - vec2(-0.12, 0.16)) - 0.52), glyph_bar(p, vec2(0.30, -0.28), vec2(0.72, -0.70), 0.15));
	} else {
		ink = glyph(4, p, 0.0);
	}
	float w = fwidth(p.y) + 1e-4;
	ink = smoothstep(-w, w, ink);
	vec3 mark = column == 0 ? vec3(0.80, 0.62, 0.36) : (column == 1 ? vec3(0.10, 0.75, 0.32) : (column == 2 ? vec3(1.0, 0.42, 0.06) : vec3(0.25, 0.62, 0.95)));
	vec3 paint = vec3(0.030, 0.045, 0.038) * (0.85 + 0.15 * sin(UV.x * 160.0) * sin(UV.y * 9.0));
	float line = step(abs(fract(x + 0.5) - 0.5), 0.006);
	ALBEDO = to_screen(mix(mix(paint, vec3(0.35, 0.20, 0.06), line), mark, ink));
	ROUGHNESS = mix(0.55, 0.4, ink);
	EMISSION = to_screen(mark * ink * 0.35);
}
