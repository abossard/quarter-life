shader_type canvas_item;
// The panel is light on dust: the room behind it, dimmed and blurred, a sheet of warm grain, and a bright edge that runs
// down while it unrolls.

uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float unrolled = 1.0;
uniform float still = 0.0;
varying float across;

void vertex() {
	across = VERTEX.x;
}

float grain(vec2 p) {
	return fract(sin(dot(floor(p), vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec4 own = COLOR;
	vec3 behind = vec3(0.0);
	for (int i = 0; i < 6; i++) {
		float a = float(i) * 1.0472;
		behind += textureLod(screen, SCREEN_UV + vec2(cos(a), sin(a)) * SCREEN_PIXEL_SIZE * 10.0, 3.4).rgb;
	}
	behind *= 0.62 / 6.0;
	vec2 px = SCREEN_UV / SCREEN_PIXEL_SIZE;
	float line = 0.95 + 0.05 * sin(px.y * 2.1 - TIME * 3.0 * (1.0 - still));
	float dust = (grain(px * 0.5 + floor(TIME * 9.0 * (1.0 - still))) - 0.5) * 0.018;
	vec3 c = mix(behind, own.rgb, own.a) * line + dust * vec3(1.0, 0.8, 0.55);
	// The lens is on the left, so there the sheet is brightest.
	c += vec3(0.105, 0.056, 0.018) * exp(-across / 210.0) * line;
	float from = 0.05;
	float y = SCREEN_UV.y;
	float edge = mix(from, 0.96, unrolled);
	c += vec3(1.0, 0.62, 0.22) * exp(-abs(y - edge) * 90.0) * (1.0 - unrolled) * 2.0;
	COLOR = vec4(c, smoothstep(0.0, 0.35, own.a) * step(y, edge + 0.002));
}
