// The surface that aged.gdshader and aged_table.gdshader share: painted metal, plastic and brass that people have used for thirty years.
// Vertex colour from the model: r is ambient occlusion, g is 1 on edges that hands and boots rub.
uniform sampler2D noise : filter_linear_mipmap_anisotropic, repeat_enable;   // r blotches, g grain, b scratches

void age(vec3 local, vec3 axis, vec2 painted, vec3 base, vec3 worn, float roughness, float worn_roughness, float metallic, float worn_metallic, float wear, float grime,
		out vec3 colour, out float metal, out float rough) {
	vec4 n = texture(noise, local.zy) * axis.x + texture(noise, local.xz) * axis.y + texture(noise, local.xy) * axis.z;
	vec4 fine = texture(noise, local.zy * 3.7) * axis.x + texture(noise, local.xz * 3.7) * axis.y + texture(noise, local.xy * 3.7) * axis.z;
	float edge = painted.g * smoothstep(0.95 - wear, 1.15 - wear, n.r * 0.6 + fine.g * 0.55);
	edge = max(edge, smoothstep(0.62, 0.8, n.b * (0.55 + wear * 0.5)) * 0.55 * wear);
	float dirt = clamp(grime * ((1.0 - painted.r) * 1.3 + smoothstep(0.45, 0.85, n.r) * 0.45), 0.0, 0.92);
	colour = mix(base * (0.86 + 0.28 * fine.g), worn, edge);
	colour = mix(colour, colour * vec3(0.34, 0.27, 0.2), dirt);
	metal = mix(metallic, worn_metallic, edge) * (1.0 - dirt * 0.6);
	rough = clamp(mix(roughness + (fine.g - 0.5) * 0.22 + dirt * 0.3, worn_roughness, edge), 0.05, 1.0);
}
