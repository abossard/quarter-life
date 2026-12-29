shader_type canvas_item;
// The keep behind a menu: blurred, cold, and dark on the left where the words are.

uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;

void fragment() {
	vec3 c = vec3(0.0);
	for (int i = 0; i < 8; i++) {
		float a = float(i) * 0.7854;
		c += textureLod(screen, SCREEN_UV + vec2(cos(a), sin(a)) * SCREEN_PIXEL_SIZE * 12.0, 3.0).rgb;
	}
	c /= 8.0;
	float g = dot(c, vec3(0.3, 0.6, 0.1));
	c = mix(vec3(g), c, 0.75) * vec3(0.72, 0.68, 0.66);
	float left = smoothstep(0.62, 0.0, UV.x);
	float edge = smoothstep(0.35, 0.95, length(UV - 0.5));
	c *= (1.0 - 0.86 * left) * (1.0 - 0.45 * edge) * 1.15;
	COLOR = vec4(c, 1.0);
}
