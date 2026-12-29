shader_type canvas_item;
// The marks on the visor. Every glyph and line is bent as if it lay on curved glass, and trails the view a little.
// Bending the vertices keeps text as sharp as the screen allows; there is no second render target.

uniform vec2 view_size = vec2(1600.0, 900.0);
uniform vec2 sway = vec2(0.0);
uniform float ui_scale = 1.0;   // of the canvas under this one; what is bent here is bent before that scale
uniform float power = 1.0;      // 0 off, 1 on; the start-up sweep and the fade
uniform float flicker = 0.0;

varying vec2 spot;

void vertex() {
	vec2 at = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	vec2 p = at / view_size * 2.0 - 1.0;
	// Columns lean out at the sides, rows arch towards the middle.
	vec2 bend = vec2(-p.x * p.y * p.y * 0.012 * view_size.x, p.y * p.x * p.x * -0.024 * view_size.y);
	VERTEX += (bend + sway * (0.6 + 0.4 * dot(p, p))) / ui_scale;
	spot = p;
}

void fragment() {
	float line = 0.95 + 0.05 * sin(SCREEN_UV.y / SCREEN_PIXEL_SIZE.y * 1.6);
	float roll = 0.05 * smoothstep(0.0, 1.0, sin(spot.y * 2.2 - TIME * 0.7) - 0.75);
	float sweep = step(spot.y, power * 2.6 - 1.3);
	COLOR.rgb *= 1.0 + roll * 3.0;
	COLOR.a *= line * sweep * smoothstep(0.0, 0.5, power) * (1.0 - flicker);
}
