shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://core/plain.gdshaderinc"
// The bloom that an eye sees round a lamp, and above it the shape of the state, as if the lens had a figure cut into it.
// Both shrink less than the lamp does, so a state reads from across a hall, and by its shape alone.
#include "state_glyph.gdshaderinc"

uniform vec3 colour : source_color = vec3(1.0, 0.6, 0.1);
uniform float energy = 0.0;
uniform int shape = 0;
uniform float ink = 1.0;          // brightness of the shape
uniform float clock = 0.0;        // moves the shape; stands still in calm mode
uniform float hop = 0.0;          // lifts it, in its own size

varying vec2 plane;               // metres from the lamp, across the eye's own plane
varying flat float size;
varying flat float figure;        // half the height of the shape

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	float away = distance(centre, CAMERA_POSITION_WORLD);
	size = 0.17 + 0.022 * away;
	figure = 0.042 + 0.0125 * away;
	vec2 reach = vec2(max(size, figure * 1.2), 0.0);
	float top = 0.105 + figure * 2.6;
	plane = vec2(VERTEX.x * 2.0 * reach.x, mix(-size, max(size, top), VERTEX.y + 0.5));
	vec3 towards = normalize(CAMERA_POSITION_WORLD - centre) * 0.09;
	vec3 spot = centre + towards + INV_VIEW_MATRIX[0].xyz * plane.x + INV_VIEW_MATRIX[1].xyz * plane.y;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(spot, 1.0);
}

void fragment() {
	vec2 p = plane / size;
	float soft = pow(max(1.0 - length(p), 0.0), 2.6);
	float streak = pow(max(1.0 - abs(p.x), 0.0), 3.0) * exp(-abs(p.y) * 34.0);
	vec2 q = (plane - vec2(0.0, 0.118 + figure * (1.15 + hop * 0.3))) / figure;
	float inside = glyph(shape, q, clock);
	float w = max(fwidth(q.y), 0.02);
	float line = smoothstep(-w, w, inside);
	float back = smoothstep(-0.30, 0.02, inside);
	vec3 bright = mix(to_light(colour), vec3(1.0), 0.12) * (1.1 + 0.6 * smoothstep(0.0, 0.12, inside));
	vec3 flare = to_light(colour) * to_light(colour) * (soft * 0.55 + streak * 0.35) * energy;
	ALBEDO = added(flare, FRAGCOORD.xy) + to_screen((bright * line + to_light(colour) * 0.20 * back) * ink);
	ALPHA = clamp(max(line * 0.9, back * 0.55) * min(ink * 2.0, 1.0), 0.0, 1.0);
}
