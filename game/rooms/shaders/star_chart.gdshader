shader_type spatial;
#include "res://core/plain.gdshaderinc"
// Painted plaster with gold leaf, after a picture (UV) that says where what is: red is gold, green a paler blue, blue shines by
// itself. UV2 runs from 0 to 1 over the panel. COLOR.r is how much of a picture lamp hangs over it: a light that costs nothing.
uniform sampler2D chart : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 night : source_color = vec3(0.105, 0.155, 0.36);
uniform vec3 pale : source_color = vec3(0.27, 0.40, 0.66);
uniform vec3 gold : source_color = vec3(0.93, 0.70, 0.34);
uniform vec3 lamp : source_color = vec3(1.0, 0.78, 0.50);
uniform float activity = 0.3;
varying vec3 world;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 345.45));
	p += dot(p, p + 34.345);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 ink = texture(chart, UV).rgb;
	vec2 p = vec2(world.x + world.z, world.y);
	float cloud = noise(p * 1.7) * 0.6 + noise(p * 5.3) * 0.4;
	float grain = noise(p * 38.0);
	vec3 paint = mix(to_light(night), to_light(pale), clamp(ink.g * 0.75 + (cloud - 0.5) * 0.28, 0.0, 1.0)) * (0.82 + 0.36 * grain);
	// Leaf that is thin in places, as leaf is after a hundred years.
	float leaf = ink.r * (0.78 + 0.22 * smoothstep(0.25, 0.6, noise(p * 21.0)));
	vec3 col = mix(paint, to_light(gold), leaf);
	ALBEDO = to_screen(col);
	METALLIC = leaf * 0.55;
	ROUGHNESS = mix(0.82, 0.34, leaf);
	SPECULAR = mix(0.3, 0.6, leaf);
	vec2 q = (UV2 - vec2(0.5, -0.06)) * vec2(1.35, 1.0);
	float shine = COLOR.r * exp(-dot(q, q) * 2.1);
	float twinkle = 0.7 + 0.3 * sin(TIME * (0.6 + 1.6 * hash(floor(p * 9.0))) + 6.28 * hash(floor(p * 9.0) + 3.0));
	EMISSION = to_screen(col * to_light(lamp) * shine * 0.9 + to_light(gold) * leaf * 0.05 + vec3(0.95, 0.88, 0.7) * ink.b * (0.10 + 0.55 * activity) * twinkle);
}
