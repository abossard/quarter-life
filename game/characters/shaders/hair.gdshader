shader_type spatial;
// Strands of hair, lashes and other cut-out parts. The solid middle writes depth, only the soft edge blends.
render_mode depth_prepass_alpha, cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://core/plain.gdshaderinc"

uniform sampler2D col : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float gloss = 0.35;
uniform float strength = 1.0;   // more than 1 makes thin strands denser
instance uniform vec4 life = vec4(0.0);    // as in person.gdshader
uniform int ages = 0;
uniform sampler2D mask : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform sampler2D grain : hint_default_black, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 own_hair : source_color = vec3(0.10, 0.07, 0.05);

#include "hair_grey.gdshaderinc"

void fragment() {
	vec4 c = to_light(texture(col, UV));
	if (ages > 0) {
		vec3 who = texture(mask, UV).rgb;
		vec4 dust = texture(grain, UV * vec2(2.0, 1.1) + vec2(life.w, fract(life.w * 7.31)));
		c.rgb = turn_grey(c.rgb, who.r, who.b, 0.42, dust, life.x, to_light(own_hair), 0.0);
	}
	ALBEDO = to_screen(c.rgb);
	ROUGHNESS = 1.0 - gloss;
	SPECULAR = 0.25;
	ANISOTROPY = 0.5;
	BACKLIGHT = c.rgb * 0.25;
	ALPHA = clamp(c.a * strength, 0.0, 1.0);
}
