shader_type spatial;
// A beam of light in dusty air: an open prism whose sides fade towards its silhouette, its far end and any surface it meets.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://core/plain.gdshaderinc"

uniform vec3 color : source_color = vec3(0.45, 0.62, 1.0);
uniform float strength = 0.25;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;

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

void fragment() {
	// UV.x runs across the beam, UV.y from the window (0) to the floor (1).
	float across = smoothstep(0.0, 0.32, UV.x) * smoothstep(1.0, 0.68, UV.x);
	float along = pow(1.0 - UV.y, 1.3) * smoothstep(0.0, 0.04, UV.y);
	float motes = 0.65 + 0.5 * noise(vec2(UV.x * 5.0 + TIME * 0.05, UV.y * 2.5 - TIME * 0.03));
	float depth = texture(depth_texture, SCREEN_UV).x;
	float soft = clamp((metres_to(depth, SCREEN_UV, INV_PROJECTION_MATRIX) + VERTEX.z) / 0.5, 0.0, 1.0);
	float near = smoothstep(0.3, 1.6, -VERTEX.z);
	ALBEDO = added(to_light(color) * strength * across * along * motes * soft * near, FRAGCOORD.xy);
}
