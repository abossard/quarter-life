shader_type spatial;
// The light under a lamp: a cone that is brightest at the shade and has no visible edge.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://core/plain.gdshaderinc"

uniform vec3 color : source_color = vec3(1.0, 0.75, 0.42);
uniform float strength = 0.2;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;

void fragment() {
	// The side of a CylinderMesh takes the upper half of its UVs.
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float depth = texture(depth_texture, SCREEN_UV).x;
	float soft = clamp((metres_to(depth, SCREEN_UV, INV_PROJECTION_MATRIX) + VERTEX.z) / 0.35, 0.0, 1.0);
	float near = smoothstep(0.3, 1.5, -VERTEX.z);
	ALBEDO = added(to_light(color) * strength * pow(facing, 3.0) * pow(clamp(1.0 - UV.y * 2.0, 0.0, 1.0), 1.6) * soft * near, FRAGCOORD.xy);
}
