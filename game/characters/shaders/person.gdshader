shader_type spatial;
// Body, clothes and face. srm: R specular, G roughness, B skin. Skin scatters light, eyes are wet, cloth is dull with a soft rim.
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D col : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D srm : hint_default_white, filter_linear_mipmap, repeat_disable;
uniform sampler2D pores : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec4 eye_uv = vec4(-1.0);          // centre, radius of the eyeball in the head texture; x < 0: no eyes here
uniform float scatter : hint_range(0.0, 1.0) = 0.4;
uniform float hard = 0.0;                  // 1 for helmets and tools: no rim, a clean gloss
uniform vec3 tint : source_color = vec3(1.0);

varying float upward;

void vertex() {
	upward = NORMAL.y;
}

void fragment() {
	vec3 c = texture(col, UV).rgb * tint;
	vec3 s = texture(srm, UV).rgb;
	float skin = s.b;
	vec2 to_eye = (UV - eye_uv.xy) / eye_uv.z;
	float eye = eye_uv.x < 0.0 ? 0.0 : 1.0 - smoothstep(0.92, 1.0, max(abs(to_eye.x), abs(to_eye.y)));
	// Everything else in the left bottom corner of the head texture is the mouth and the eye sockets.
	float mouth = eye_uv.x < 0.0 ? 0.0 : (1.0 - eye) * step(UV.x, eye_uv.x - eye_uv.z) * step(eye_uv.y - eye_uv.z * 2.6, UV.y);

	vec3 n = texture(nor, UV).rgb;
	vec2 micro = texture(pores, UV * 9.0).rg - 0.5;
	float near = 1.0 - smoothstep(1.2, 3.5, length(VERTEX));
	n.rg += micro * 0.55 * skin * near;

	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	float cloth = (1.0 - skin) * (1.0 - eye) * (1.0 - hard);
	c *= mix(1.0, 0.55, mouth);
	c *= 1.0 - cloth * smoothstep(0.35, 0.95, dot(c, vec3(0.33))) * 0.42;   // painted white is brighter than any real cloth
	c += c * fresnel * cloth * 0.9;

	// The iris is deep, and the upper lid shades the ball: without both, eyes look lit from inside.
	vec3 ball = mix(c, c * c, 0.75) * mix(1.0, 0.35, smoothstep(0.05, 0.60, upward));
	ALBEDO = mix(c, ball, eye);
	NORMAL_MAP = mix(n, vec3(0.5, 0.5, 1.0), eye);
	NORMAL_MAP_DEPTH = mix(1.0, 0.0, eye);
	float rough = mix(s.g, s.g * 0.6 + 0.1, hard);
	ROUGHNESS = mix(max(rough, 0.47 * skin), 0.07, eye);
	SPECULAR = mix(mix(0.12 + s.r * 0.4, 0.20 + s.r * 0.28, skin), 0.6, eye);
	SSS_STRENGTH = scatter * skin * (1.0 - eye);
	BACKLIGHT = c * vec3(0.55, 0.16, 0.10) * skin * 0.45;
	// A little of its own light keeps the white of the eye from going black under the lid.
	EMISSION = ball * eye * 0.02;
}
