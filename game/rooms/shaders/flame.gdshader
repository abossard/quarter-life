shader_type spatial;
// One tongue of fire on a quad that turns round the vertical axis to the camera. Works in a MultiMesh:
// INSTANCE_CUSTOM.x is a seed. Drive `heat` with the room's activity.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://core/plain.gdshaderinc"

uniform float heat : hint_range(0.0, 2.0) = 1.0;
uniform float energy = 3.0;
uniform float speed = 1.4;
uniform float detail = 2.2;
uniform vec3 core : source_color = vec3(1.0, 0.86, 0.55);
uniform vec3 body : source_color = vec3(1.0, 0.42, 0.08);
uniform vec3 tip : source_color = vec3(0.75, 0.09, 0.02);

varying float seed;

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
	seed = INSTANCE_CUSTOM.x * 37.0 + fract(MODEL_MATRIX[3].x * 3.7 + MODEL_MATRIX[3].z * 5.1) * 11.0;
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz));
	vec3 scale = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), 1.0);
	mat4 turned = mat4(vec4(side * scale.x, 0.0), vec4(0.0, scale.y, 0.0, 0.0), vec4(cross(side, vec3(0.0, 1.0, 0.0)), 0.0), MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * turned;
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	float t = TIME * speed + seed;
	float sway = (noise(vec2(p.y * 1.3 - t * 1.1, seed)) - 0.5) * p.y * 1.1;
	float lick = noise(vec2((p.x + sway) * detail + seed, p.y * detail * 1.3 - t * 2.1)) * 0.6 + noise(vec2((p.x + sway) * detail * 2.3, p.y * detail * 2.6 - t * 3.7)) * 0.4;
	float h = p.y / clamp(0.55 + 0.45 * heat, 0.2, 1.0);
	float width = 0.78 * sqrt(clamp(h * 3.5, 0.0, 1.0)) * pow(clamp(1.0 - h, 0.0, 1.0), 0.75);
	float edge = width - abs(p.x + sway) - (lick - 0.35) * 0.55 * h;
	float a = smoothstep(0.0, 0.26, edge);
	float hot = clamp(edge * 1.7 + (1.0 - h) * 0.25 - lick * 0.25, 0.0, 1.0);
	vec3 c = mix(to_light(tip), to_light(body), smoothstep(0.02, 0.35, hot));
	c = mix(c, to_light(core), smoothstep(0.38, 0.8, hot));
	ALBEDO = added(c * energy * a * (0.55 + 0.6 * heat), FRAGCOORD.xy);
}
