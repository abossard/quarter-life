shader_type spatial;
render_mode specular_schlick_ggx;
#include "res://core/plain.gdshaderinc"
// One used surface. Everything is in object space, so a part can move without its dirt swimming.
#include "aged.gdshaderinc"

uniform vec3 base : source_color = vec3(0.7);
uniform vec3 worn : source_color = vec3(0.8);
uniform float roughness = 0.6;
uniform float worn_roughness = 0.4;
uniform float metallic = 0.0;
uniform float worn_metallic = 0.0;
uniform float wear = 0.5;
uniform float grime = 0.5;
uniform float tile = 3.0;
uniform float shine = 0.0;       // light of its own, in its own colour

varying vec3 local;
varying vec3 axis;

void vertex() {
	local = VERTEX * tile;
	axis = pow(abs(NORMAL), vec3(6.0));
	axis /= axis.x + axis.y + axis.z;
}

void fragment() {
	vec3 colour;
	float metal;
	float rough;
	age(local, axis, COLOR.rg, to_light(base), to_light(worn), roughness, worn_roughness, metallic, worn_metallic, wear, grime, colour, metal, rough);
	ALBEDO = to_screen(colour);
	METALLIC = metal;
	ROUGHNESS = rough;
	AO = mix(1.0, COLOR.r, 0.85);
	AO_LIGHT_AFFECT = 0.35;
	EMISSION = to_screen(to_light(base) * shine);
}
