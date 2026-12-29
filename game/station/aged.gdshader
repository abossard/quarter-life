shader_type spatial;
render_mode specular_schlick_ggx;
// Painted metal, plastic and brass that people have used for thirty years.
// Vertex colour from the model: r is ambient occlusion, g is 1 on edges that hands and boots rub.
// Everything is in object space, so a part can move without its dirt swimming.

uniform vec3 base : source_color = vec3(0.7);
uniform vec3 worn : source_color = vec3(0.8);
uniform float roughness = 0.6;
uniform float worn_roughness = 0.4;
uniform float metallic = 0.0;
uniform float worn_metallic = 0.0;
uniform float wear = 0.5;
uniform float grime = 0.5;
uniform float tile = 3.0;
uniform vec3 emission : source_color = vec3(0.0);
uniform sampler2D noise : filter_linear_mipmap_anisotropic, repeat_enable;   // r blotches, g grain, b scratches

varying vec3 local;
varying vec3 axis;

void vertex() {
	local = VERTEX * tile;
	axis = pow(abs(NORMAL), vec3(6.0));
	axis /= axis.x + axis.y + axis.z;
}

void fragment() {
	vec4 n = texture(noise, local.zy) * axis.x + texture(noise, local.xz) * axis.y + texture(noise, local.xy) * axis.z;
	vec4 fine = texture(noise, local.zy * 3.7) * axis.x + texture(noise, local.xz * 3.7) * axis.y + texture(noise, local.xy * 3.7) * axis.z;
	float edge = COLOR.g * smoothstep(0.95 - wear, 1.15 - wear, n.r * 0.6 + fine.g * 0.55);
	edge = max(edge, smoothstep(0.62, 0.8, n.b * (0.55 + wear * 0.5)) * 0.55 * wear);
	float cavity = 1.0 - COLOR.r;
	float dirt = clamp(grime * (cavity * 1.3 + smoothstep(0.45, 0.85, n.r) * 0.45), 0.0, 0.92);
	vec3 col = mix(base * (0.86 + 0.28 * fine.g), worn, edge);
	col = mix(col, col * vec3(0.34, 0.27, 0.2), dirt);
	ALBEDO = col;
	METALLIC = mix(metallic, worn_metallic, edge) * (1.0 - dirt * 0.6);
	ROUGHNESS = clamp(mix(roughness + (fine.g - 0.5) * 0.22 + dirt * 0.3, worn_roughness, edge), 0.05, 1.0);
	AO = mix(1.0, COLOR.r, 0.85);
	AO_LIGHT_AFFECT = 0.35;
	EMISSION = emission;
}
