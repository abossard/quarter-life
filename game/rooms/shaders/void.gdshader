shader_type spatial;
// Laid over everything that belongs to a theme while the room changes: first it goes dark and only the surveyor's grid is
// left, then a wave runs through the room, and behind it the new walls are real.
render_mode unshaded, fog_disabled, shadows_disabled, depth_draw_never, cull_back;
#include "res://core/plain.gdshaderinc"

uniform float dark = 0.0;        // how much of the room is gone
uniform float grid = 0.0;        // strength of the lines
uniform float wave = -1.0;       // metres that the wave has run
uniform vec3 source;             // where it started
uniform vec3 ink : source_color = vec3(1.0, 0.55, 0.12);
varying vec3 world;
varying vec3 face;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = abs(normalize(MODEL_NORMAL_MATRIX * NORMAL));
	// A hair in front of the surface that it hides.
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION.z += 0.00002 * POSITION.w;
}

float lines(vec3 p, float width) {
	vec3 w = fwidth(p) * width + 1e-5;
	vec3 d = abs(fract(p - 0.5) - 0.5);
	vec3 l = (1.0 - smoothstep(w, w * 1.8, d)) * clamp(1.4 - w * 2.2, 0.0, 1.0);
	l *= 1.0 - smoothstep(0.6, 0.9, face);
	return max(l.x, max(l.y, l.z));
}

void fragment() {
	float ahead = distance(world, source) - wave;
	float gone = dark * smoothstep(-0.05, 0.35, ahead);
	float mesh = max(lines(world, 0.9), lines(world * 5.0, 0.5) * 0.16);
	// Close to the wave the lines light up; far from it they fall off into the dark.
	float near = exp(-max(ahead, 0.0) * 0.55) + 0.32 * exp(-length(VERTEX) * 0.09);
	float front = exp(-abs(ahead) * 9.0) * step(0.0, wave);
	ALBEDO = to_screen(to_light(ink) * (mesh * near * grid * 1.5 + front * 2.2));
	ALPHA = clamp(max(gone, front * 0.8 * dark), 0.0, 1.0);
}
