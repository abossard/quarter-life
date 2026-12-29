shader_type spatial;
render_mode specular_schlick_ggx, cull_disabled;
#include "res://core/plain.gdshaderinc"
// A candle of any height. The mesh holds places only: UV.x is how far up, UV.y the part: 0 the pool in the dish, 1 the candle, 2 the wick.

uniform float height = 0.1;       // metres of wax over the dish
uniform float pool = 0.0;         // 0 clean … 1 the dish is full of wax
uniform float lit = 1.0;

varying float below;              // metres below the flame
varying float wick;
varying float puddle;

float run(float a) {              // where the wax ran down, round the candle
	return pow(max(0.0, sin(a * 3.0 + 0.7) * 0.6 + sin(a * 5.0 + 2.1) * 0.5 - 0.15), 1.5);
}

void vertex() {
	float a = atan(VERTEX.z, VERTEX.x);
	wick = step(1.5, UV.y);
	puddle = step(UV.y, 0.5);
	if (UV.y < 0.5) {
		// A full dish has the round edge of the dish, or the wax would come out underneath.
		float edge = 0.62 + 0.36 * pool + (0.07 * sin(a * 3.0 + 1.0) + 0.05 * sin(a * 7.0)) * (1.0 - 0.85 * pool);
		VERTEX.xz *= edge * mix(0.45, 1.0, pool);
		VERTEX.y = VERTEX.y * (0.3 + 0.9 * pool);
		NORMAL = normalize(vec3(VERTEX.x * 7.0, 1.0, VERTEX.z * 7.0));
		below = height;
	} else if (UV.y < 1.5) {
		float down = (1.0 - UV.x) * height;
		float r = length(VERTEX.xz);
		float bead = run(a) * (0.0032 * smoothstep(0.0, 0.012, down) + 0.0022 * smoothstep(0.03 + 0.05 * fract(sin(a * 9.0) * 4.0), 0.0, abs(down - 0.035)));
		float foot = 0.010 * pool * smoothstep(0.022, 0.0, height - down);
		VERTEX.xz *= (r + (bead + foot) * step(0.006, r)) / max(r, 1e-4);
		VERTEX.y += UV.x * height;
		below = down;
	} else {
		VERTEX.y += height;
		below = 0.0;
	}
}

void fragment() {
	vec3 wax = mix(vec3(0.80, 0.70, 0.52), vec3(0.72, 0.58, 0.38), puddle);
	ALBEDO = to_screen(mix(wax, vec3(0.015, 0.012, 0.010), wick));
	ROUGHNESS = mix(0.38, 0.9, wick);
	SPECULAR = 0.45;
	// Light that sinks into the wax from the flame.
	EMISSION = to_screen(vec3(1.0, 0.42, 0.10) * (exp(-below * 34.0) * 0.85 + 0.03) * lit * (1.0 - wick) + vec3(1.0, 0.25, 0.04) * wick * 1.5 * lit);
	// The rings are bent in here, so the winding says little: every side that is seen is an outer side.
	if (dot(NORMAL, VIEW) < 0.0) { NORMAL = -NORMAL; }
}
