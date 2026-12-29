shader_type spatial;
// Mist that lies in a box on the floor, for the renderer that knows no FogVolume. A few looks along the ray say how much of it
// is in the way. It shines by itself, in the colour that the lamps near it would give it.
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_front, shadows_disabled, fog_disabled;
#include "res://core/plain.gdshaderinc"

uniform vec3 shine : source_color = vec3(0.3, 0.6, 0.3);
uniform vec3 size = vec3(8.0, 1.0, 6.0);
uniform float density = 0.2;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;

varying flat vec3 eye;
varying vec3 at;

void vertex() {
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	at = VERTEX;
}

float thickness(vec3 p) {
	vec3 rim = (size * 0.5 - abs(p)) / vec3(1.6, 0.25, 1.6);
	float swirl = sin(p.x * 1.7 + TIME * 0.21) + sin(p.z * 2.1 - TIME * 0.17 + p.x) + sin(p.x * 0.6 - p.z * 0.9 + TIME * 0.11);
	return clamp(exp2(-3.0 * p.y), 0.0, 1.5) * clamp(rim.x, 0.0, 1.0) * clamp(rim.y, 0.0, 1.0) * clamp(rim.z, 0.0, 1.0) * (1.0 + swirl * 0.22);
}

void fragment() {
	vec3 ray = normalize(at - eye);
	vec3 a = (-size * 0.5 - eye) / ray;
	vec3 b = (size * 0.5 - eye) / ray;
	vec3 low = min(a, b);
	vec3 high = max(a, b);
	float wall = metres_to(texture(depth_texture, SCREEN_UV).x, SCREEN_UV, INV_PROJECTION_MATRIX) / -normalize(VERTEX).z;
	float from = max(max(low.x, max(low.y, low.z)), 0.05);
	float to = min(min(high.x, min(high.y, high.z)), wall);
	if (to <= from) {
		discard;
	}
	float shift = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	float sum = 0.0;
	for (int i = 0; i < 6; i++) {
		sum += thickness(eye + ray * mix(from, to, (float(i) + shift) / 6.0));
	}
	ALBEDO = shine;
	ALPHA = 1.0 - exp(-sum / 6.0 * (to - from) * density);
}
