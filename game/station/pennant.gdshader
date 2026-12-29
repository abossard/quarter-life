shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://core/plain.gdshaderinc"
// Cloth on a mast in a draught that never quite stops. UV.x: from the mast to the tip.
uniform vec3 colour : source_color = vec3(0.6, 0.1, 0.1);
uniform float leader = 0.0;

void vertex() {
	float phase = MODEL_MATRIX[3].x * 1.7 + MODEL_MATRIX[3].z * 2.3;
	float free = smoothstep(0.0, 0.25, UV.x);
	float w = UV.x * 9.0 - TIME * 2.6 + phase;
	VERTEX.z += sin(w) * 0.020 * free + sin(w * 0.53 + UV.y * 1.5) * 0.014 * free;
	VERTEX.y += -0.050 * UV.x * UV.x + sin(TIME * 0.7 + phase) * 0.010 * free;
	NORMAL = normalize(vec3(-cos(w) * 0.42 * free, 0.0, 1.0));
}

void fragment() {
	float hem = smoothstep(0.06, 0.03, min(UV.y, 1.0 - UV.y)) + smoothstep(0.035, 0.02, UV.x);
	float band = leader * smoothstep(0.02, 0.0, abs(UV.x - 0.16) - 0.035);
	float weave = 0.93 + 0.07 * sin(UV.x * 900.0) * sin(UV.y * 420.0);
	vec3 gold = vec3(0.72, 0.44, 0.10);
	ALBEDO = mix(to_light(colour), gold, clamp(max(hem * 0.8, band), 0.0, 1.0)) * weave;
	ROUGHNESS = 0.88;
	// Thin cloth lets the light of the room through; without it a team could not be seen in the dark.
	EMISSION = to_screen(ALBEDO * 0.16);
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	ALBEDO = to_screen(ALBEDO);
}
