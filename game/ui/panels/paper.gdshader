shader_type canvas_item;
// Blueprint paper: grid, fibre, two folds, and the ring that somebody's mug left.

uniform vec4 paper : source_color = vec4(0.047, 0.13, 0.22, 1.0);

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float grid(vec2 p, float step_size, float width) {
	vec2 g = abs(fract(p / step_size - 0.5) - 0.5) * step_size;
	vec2 aa = fwidth(p);
	vec2 l = 1.0 - smoothstep(vec2(width), vec2(width) + aa, g);
	return max(l.x, l.y);
}

void fragment() {
	// Everything in units of 1/900 of the height, so the grid is square and the same at any size.
	float aspect = dFdy(UV.y) / max(dFdx(UV.x), 1e-9);
	vec2 p = vec2(UV.x * aspect, UV.y) * 900.0;
	vec3 c = paper.rgb;
	c *= 0.90 + 0.16 * noise(p * 0.012) + 0.05 * noise(p * 0.7);
	c += vec3(0.30, 0.50, 0.72) * (grid(p, 22.5, 0.35) * 0.055 + grid(p, 112.5, 0.6) * 0.085);
	float w = aspect * 900.0;
	c += vec3(0.05, 0.08, 0.11) * exp(-abs(p.x - w * 0.333) / 2.5) * 0.6;
	c -= vec3(0.02, 0.03, 0.04) * exp(-abs(p.x - w * 0.337) / 5.0);
	c += vec3(0.05, 0.08, 0.11) * exp(-abs(p.y - 455.0) / 2.5) * 0.45;
	vec2 m = p - vec2(w * 0.345, 812.0);
	float r = length(m) + noise(m * 0.06) * 3.0;
	float a = atan(m.y, m.x);
	float ring = exp(-pow((r - 58.0) / 2.6, 2.0)) * (0.55 + 0.45 * noise(vec2(a * 3.0, 2.0))) + 0.25 * smoothstep(58.0, 40.0, r) * noise(m * 0.03);
	c = mix(c, vec3(0.13, 0.085, 0.045), clamp(ring, 0.0, 1.0) * 0.8);
	float v = length((UV - 0.5) * vec2(1.05, 1.0));
	c *= 1.0 - 0.5 * smoothstep(0.38, 0.9, v);
	COLOR = vec4(c, 1.0);
}
