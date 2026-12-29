shader_type canvas_item;
// Panels: what lies behind them, blurred and darkened, under the panel's own colour.

uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float blur = 3.2;
uniform float gain = 0.5;

void fragment() {
	vec4 own = COLOR;
	vec3 behind = vec3(0.0);
	for (int i = 0; i < 6; i++) {
		float a = float(i) * 1.0472;
		behind += textureLod(screen, SCREEN_UV + vec2(cos(a), sin(a)) * SCREEN_PIXEL_SIZE * 9.0, blur).rgb;
	}
	behind = behind / 6.0 * gain;
	float weave = 0.985 + 0.015 * sin(SCREEN_UV.y / SCREEN_PIXEL_SIZE.y * 2.1);
	COLOR = vec4(mix(behind, own.rgb, own.a) * weave, smoothstep(0.0, 0.35, own.a));
}
