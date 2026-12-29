shader_type spatial;
#include "res://core/plain.gdshaderinc"
// The eye of a drone: an iris that looks around, narrows, and blinks.
uniform vec3 colour : source_color = vec3(1.0, 0.6, 0.15);
uniform vec2 look = vec2(0.0);
uniform float lid = 1.0;         // 1 open, 0 shut
uniform float energy = 1.0;
varying vec3 at;

void vertex() { at = VERTEX; }

void fragment() {
	vec2 p = at.xy / 0.0225 - look * 0.32;
	float r = length(p);
	float pupil = smoothstep(0.24, 0.17, r);
	float iris = smoothstep(0.72, 0.6, r) * (1.0 - pupil);
	float blades = 0.72 + 0.28 * cos(atan(p.y, p.x) * 14.0);
	float open = smoothstep(lid + 0.03, lid - 0.03, abs(at.y / 0.0225));
	vec3 glow = to_light(colour) * (iris * blades * 2.6 + pupil * 5.5 + 0.10 * smoothstep(1.0, 0.5, r)) * open;
	ALBEDO = to_screen(mix(vec3(0.30, 0.17, 0.07), vec3(0.015), open));
	METALLIC = 1.0 - open;
	ROUGHNESS = mix(0.35, 0.05, open);
	EMISSION = to_screen(glow * energy);
}
