shader_type spatial;
// Crown and peak of a cloth cap. On the crown UV.y runs round the head from the brow, UV.x from the button to the rim.
render_mode specular_schlick_ggx, cull_disabled;
#include "res://core/plain.gdshaderinc"

uniform vec3 paint : source_color = vec3(0.85, 0.47, 0.34);
uniform bool crown = true;

float cover(float d) {
	return clamp(0.5 - d / max(fwidth(d), 0.0001), 0.0, 1.0);
}

void fragment() {
	vec3 c = to_light(paint);
	vec3 ink = dot(to_light(paint), vec3(0.3, 0.6, 0.1)) > 0.12 ? vec3(0.02) : vec3(0.75, 0.68, 0.55);
	float height = 0.5;
	if (crown) {
		float r = UV.x;
		float turn = fract(UV.y * 6.0) - 0.5;                 // six panels; a seam runs up the brow and one up the nape
		float edge = (0.5 - abs(turn)) / 6.0 * 6.2832 * r;    // to the nearest seam
		c *= 1.0 - 0.42 * exp(-edge * 90.0);
		c *= 1.0 - 0.22 * (cover(abs(edge - 0.035) - 0.004));
		c = mix(c, c * 0.35, cover(length(vec2(turn / 6.0 * 6.2832 * r, r - 0.52)) - 0.022));
		c = mix(c, to_light(paint) * 0.55, cover(r - 0.055));
		// The mark of the house on the brow.
		vec2 q = UV2 - vec2(0.0, 0.040);
		float far = length(q);
		float quarter = max(far - 0.0088, max(-q.x, -q.y));
		float front = step(abs(fract(UV.y + 0.5) - 0.5), 0.2);
		c = mix(c, ink, front * cover(min(abs(far - 0.0140) - 0.0018, quarter)));
	} else {
		float line = abs(fract(UV.x * 9.0) - 0.5);
		c *= 1.0 - 0.16 * smoothstep(0.42, 0.5, line);
	}
	vec2 thread = UV * vec2(260.0, 900.0);
	float near = 1.0 - smoothstep(0.3, 2.5, fwidth(thread.x) + fwidth(thread.y));
	ALBEDO = to_screen(c * (0.93 + 0.07 * sin(thread.x) * sin(thread.y) * near));
	ROUGHNESS = 0.88;
	SPECULAR = 0.25;
	RIM = 0.18;
	RIM_TINT = 0.7;
}
