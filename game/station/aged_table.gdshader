shader_type spatial;
render_mode specular_schlick_ggx;
#include "res://core/plain.gdshaderinc"
// The same as aged.gdshader for a mesh of many surfaces: UV.x names the row of the table that holds the values of each.
#include "aged.gdshaderinc"

uniform sampler2D table : filter_nearest, repeat_disable;

varying vec3 local;
varying vec3 axis;
varying flat vec4 base;      // linear colour, roughness
varying flat vec4 worn;      // the same where it is worn
varying flat vec4 rest;      // metallic, worn metallic, wear, grime
varying flat float shine;

void vertex() {
	int row = int(UV.x);
	base = texelFetch(table, ivec2(0, row), 0);
	worn = texelFetch(table, ivec2(1, row), 0);
	rest = texelFetch(table, ivec2(2, row), 0);
	vec4 more = texelFetch(table, ivec2(3, row), 0);
	shine = more.g;
	local = VERTEX * more.r;
	axis = pow(abs(NORMAL), vec3(6.0));
	axis /= axis.x + axis.y + axis.z;
}

void fragment() {
	vec3 colour;
	float metal;
	float rough;
	age(local, axis, COLOR.rg, base.rgb, worn.rgb, base.a, worn.a, rest.x, rest.y, rest.z, rest.w, colour, metal, rough);
	ALBEDO = to_screen(colour);
	METALLIC = metal;
	ROUGHNESS = rough;
	AO = mix(1.0, COLOR.r, 0.85);
	AO_LIGHT_AFFECT = 0.35;
	EMISSION = to_screen(base.rgb * shine);
}
