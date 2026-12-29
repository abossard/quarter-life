shader_type spatial;
// Strands of hair, lashes and other cut-out parts. The solid middle writes depth, only the soft edge blends.
render_mode depth_prepass_alpha, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D col : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float gloss = 0.35;
uniform float strength = 1.0;   // more than 1 makes thin strands denser

void fragment() {
	vec4 c = texture(col, UV);
	ALBEDO = c.rgb;
	ROUGHNESS = 1.0 - gloss;
	SPECULAR = 0.25;
	ANISOTROPY = 0.5;
	BACKLIGHT = c.rgb * 0.25;
	ALPHA = clamp(c.a * strength, 0.0, 1.0);
}
