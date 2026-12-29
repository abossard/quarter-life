shader_type spatial;
render_mode unshaded;
#include "res://core/plain.gdshaderinc"
// What one sees through the leaded window of the office: the sky of the keep, the edge of the moor, and a few lamps far
// below. It is found by the direction of the look, so that it moves behind the panes like something that is far away.
uniform sampler2D panorama : source_color, filter_linear, repeat_enable;
uniform vec2 middle = vec2(-3.7, 0.62);      // of the window, in the space of the office: z, and y of the sill
uniform vec3 zenith : source_color = vec3(0.10, 0.17, 0.36);
uniform vec3 horizon : source_color = vec3(0.36, 0.50, 0.74);
uniform vec3 moor : source_color = vec3(0.035, 0.055, 0.10);
varying vec3 ray;
varying vec2 at;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float soft(float x) { float i = floor(x); float f = fract(x); f = f * f * (3.0 - 2.0 * f); return mix(hash(vec2(i, 3.0)), hash(vec2(i + 1.0, 3.0)), f); }

void vertex() {
	ray = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD;
	at = vec2(VERTEX.z - middle.x, VERTEX.y - middle.y);
}

void fragment() {
	// Diamonds of glass, each a little askew and of another melt.
	vec2 q = vec2(at.x / 0.205, at.y / 0.30);
	vec2 cell = vec2(q.x + q.y, q.x - q.y);
	vec2 id = floor(cell);
	vec2 in_cell = abs(fract(cell) - 0.5);
	float lead = smoothstep(0.462, 0.478, max(in_cell.x, in_cell.y));
	float melt = hash(id);
	vec3 d = normalize(ray) + (vec3(hash(id + 3.1), hash(id + 7.7), hash(id + 5.3)) - 0.5) * 0.030;
	d = normalize(d);
	float az = atan(d.z, d.x);
	float up = d.y;
	vec3 photo = to_light(texture(panorama, vec2(az / 6.28318 + 0.5, acos(clamp(up, -1.0, 1.0)) / 3.14159))).rgb;
	float light = dot(photo, vec3(0.3, 0.55, 0.15));
	vec3 sky = mix(to_light(horizon), to_light(zenith), pow(clamp(up, 0.0, 1.0), 0.45)) * clamp(0.5 + light * 3.4, 0.5, 1.6);
	sky += max(photo - vec3(0.24), vec3(0.0)) * 3.0;
	float ridge = -0.035 + 0.055 * soft(az * 7.0 + 2.0) + 0.018 * soft(az * 31.0);
	float far_ridge = 0.02 + 0.07 * soft(az * 4.0 + 9.0);
	vec3 c = mix(sky, mix(to_light(horizon), to_light(moor), 0.55), smoothstep(far_ridge + 0.004, far_ridge - 0.004, up));
	vec3 ground = mix(to_light(moor), to_light(horizon) * 0.42, smoothstep(-0.30, -0.02, up) * 0.5);
	c = mix(c, ground, smoothstep(ridge + 0.004, ridge - 0.004, up));
	// Lamps of a village under the ridge.
	vec2 g = vec2(az * 46.0, up * 60.0);
	vec2 house = floor(g);
	float lit = step(0.90, hash(house + 11.0)) * step(-0.17, up) * step(up, ridge - 0.02);
	vec2 off = fract(g) - vec2(0.3 + 0.4 * hash(house), 0.5);
	c += vec3(1.0, 0.62, 0.26) * lit * exp(-dot(off, off) * 46.0) * (1.3 + 0.3 * sin(TIME * (1.0 + melt * 2.0) + melt * 9.0));
	// A border of coloured glass, and the old greenish melt of the rest.
	float border = step(0.655, abs(at.x)) + step(at.y, 0.10);
	vec3 tint = mix(vec3(0.84, 0.95, 0.92), vec3(0.97, 1.0, 1.0), melt);
	tint = mix(tint, mix(vec3(1.25, 0.66, 0.20), vec3(1.05, 0.24, 0.16), step(0.6, melt)), clamp(border, 0.0, 1.0) * 0.85);
	c *= tint * (0.90 + 0.18 * hash(id + 1.7));
	// Cold air stands in the corners of the panes.
	c += vec3(0.05, 0.06, 0.08) * smoothstep(0.30, 0.48, max(in_cell.x, in_cell.y));
	ALBEDO = to_screen(mix(c * 1.15, vec3(0.012, 0.013, 0.016), lead));
}
