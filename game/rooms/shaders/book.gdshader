shader_type spatial;
// Books in a MultiMesh of unit boxes, spine to +Z. INSTANCE_CUSTOM: rgb = leather, a = seed. Bands, title and pages are drawn here.
render_mode diffuse_burley;
#include "res://core/plain.gdshaderinc"

varying vec3 local;
varying vec3 face;
varying flat vec3 leather;
varying flat float seed;
varying flat vec3 dims;

float hash(float n) {
	return fract(sin(n * 91.345) * 47453.5453);
}

void vertex() {
	local = VERTEX;
	face = NORMAL;
	leather = INSTANCE_CUSTOM.rgb;
	seed = INSTANCE_CUSTOM.a;
	dims = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
}

void fragment() {
	vec3 col = leather;
	float rough = 0.62;
	float metal = 0.0;
	if (face.z > 0.5) {
		float x = local.x * 2.0;
		float y = (local.y + 0.5) * dims.y;
		float gold = 0.0;
		float bands = floor(3.0 + hash(seed + 1.0) * 3.0);
		float b = abs(fract((local.y + 0.5) * bands) - 0.5) * dims.y / bands;
		float raised = smoothstep(0.007, 0.004, b);
		gold = max(gold, smoothstep(0.0012, 0.0006, abs(b - 0.008)) * step(0.35, hash(seed + 2.0)));
		// A label with a few strokes of lettering.
		float at = 0.62 + 0.2 * hash(seed + 3.0);
		float in_label = step(abs(local.y + 0.5 - at), 0.085) * step(abs(x), 0.78) * step(0.45, hash(seed + 4.0));
		vec3 label = mix(vec3(0.05, 0.035, 0.03), vec3(0.32, 0.05, 0.04), step(0.5, hash(seed + 5.0)));
		col = mix(col, label, in_label);
		float row = (local.y + 0.5 - at) * 26.0;
		float letters = in_label * step(abs(fract(row) - 0.5), 0.2) * step(0.35, hash(floor(row) * 3.1 + floor(local.x * 24.0) + seed * 7.0)) * step(abs(x), 0.6);
		gold = max(gold, letters);
		// Worn at the head and the tail.
		float wear = smoothstep(0.012, 0.0, min(y, dims.y - y)) * 0.5 + smoothstep(0.75, 1.0, abs(x)) * 0.35;
		col = mix(col, col * 1.9 + 0.03, wear * hash(seed + 6.0));
		col = mix(col, vec3(0.85, 0.6, 0.24), gold * 0.85);
		metal = gold * 0.8;
		rough = mix(rough, 0.35, gold);
		col *= 1.0 + raised * 0.35;
		// The back of a book is round.
		NORMAL_MAP = vec3(0.5 + x * 0.32, 0.5, 0.9);
		NORMAL_MAP_DEPTH = 1.0;
	} else if (abs(face.y) > 0.5) {
		float board = max(abs(local.x) * dims.x - dims.x * 0.5 + 0.004, local.z * dims.z - dims.z * 0.5 + 0.006);
		float leaves = 0.85 + 0.15 * hash(floor(local.x * dims.x * 900.0));
		col = mix(vec3(0.62, 0.53, 0.38) * leaves, leather, step(0.0, board));
	}
	ALBEDO = to_screen(col);
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.35;
}
