shader_type spatial;
// A hanging banner. The face is a texture that Room draws once; the hem moves, the pole end does not.
render_mode cull_disabled, diffuse_burley;
#include "res://core/plain.gdshaderinc"

uniform sampler2D face : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D weave : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float amplitude = 0.05;
uniform float phase = 0.0;
uniform vec2 size = vec2(1.0, 3.0);
uniform float glow = 0.0;
uniform vec3 dye : source_color = vec3(0.2, 0.02, 0.03);   // takes the place of pure blue in the face
varying float fold;

void vertex() {
	float seed = MODEL_MATRIX[3].x * 1.3 + MODEL_MATRIX[3].z * 0.7;
	float drop = UV.y;
	float x = UV.x * size.x;
	float w1 = sin(x * 5.2 + drop * 3.0 + phase * 1.3 + seed);
	float w2 = sin(x * 2.1 - drop * 5.5 + phase * 0.8 + seed * 2.0);
	// The standing folds of heavy cloth, and the slow swing on top.
	float still = sin(x * 9.0 + seed) * 0.016 * (0.35 + drop);
	fold = still * 40.0 + w1 * drop;
	VERTEX.z += still + (w1 * 0.35 + w2 * 0.65) * amplitude * drop * drop;
	float slope = cos(x * 9.0 + seed) * 0.144 * (0.35 + drop) + cos(x * 5.2 + drop * 3.0 + phase * 1.3 + seed) * 1.8 * amplitude * drop * drop;
	NORMAL = normalize(vec3(-slope, 0.0, 1.0));
	TANGENT = normalize(vec3(1.0, 0.0, slope));
}

void fragment() {
	// Painted on both sides: who stands behind it reads no mirror writing.
	vec4 t = to_light(texture(face, FRONT_FACING ? UV : vec2(1.0 - UV.x, UV.y)));
	if (t.a < 0.5) {
		discard;
	}
	float wool = clamp(t.b - max(t.r, t.g), 0.0, 1.0);
	t.rgb = vec3(t.rg, t.b - wool) + to_light(dye) * wool;
	ALBEDO = to_screen(t.rgb);
	NORMAL_MAP = texture(weave, UV * size * 1.8).rgb;
	NORMAL_MAP_DEPTH = 0.8;
	ROUGHNESS = 0.85;
	SPECULAR = 0.3;
	BACKLIGHT = t.rgb * 0.35;
	EMISSION = to_screen(t.rgb * glow);
}
