shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://core/plain.gdshaderinc"
// Hair from shells: the same skin drawn many times, each a little further out, with less and less of every hair left.
// Colour of a vertex: red = stripes, green = white parts, blue = length of the hair, alpha = moves with the breath.
uniform vec3 ginger : source_color = vec3(0.64, 0.42, 0.25);
uniform vec3 stripe : source_color = vec3(0.34, 0.19, 0.09);
uniform vec3 cream : source_color = vec3(0.92, 0.86, 0.76);
uniform float reach = 0.0125;
uniform float hairs = 560.0;
uniform float breath = 0.0;
varying vec4 mark;
varying vec3 skin;
varying float shell;

float hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}
float soft(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	mark = COLOR;
	skin = VERTEX;
	shell = INSTANCE_CUSTOM.x;
	float swell = breath * mark.a * 0.0052;
	// Combed from the head to the tail, and a little down.
	vec3 comb = normalize(cross(vec3(0.0, 1.0, 0.0), VERTEX + vec3(0.0001, 0.0, 0.0)));
	comb = normalize(comb - NORMAL * dot(comb, NORMAL) + vec3(0.0, -0.35, 0.0));
	float h = shell * reach * mark.b * (0.75 + 0.5 * soft(VERTEX * 90.0));
	VERTEX += NORMAL * (swell + h) + comb * h * shell * 0.85;
	VERTEX.y = max(VERTEX.y, 0.0006);
}

void fragment() {
	vec3 q = skin * hairs;
	vec3 cell = floor(q);
	float r = hash3(cell);
	float tall = 0.35 + 0.65 * r;
	vec3 middle = vec3(hash3(cell + 7.1), hash3(cell + 3.7), hash3(cell + 11.3)) * 0.4 + 0.3;
	float d = length(fract(q) - middle);
	if (shell > 0.0 && (shell > tall || d > 0.62 * (1.0 - shell / tall * 0.8))) {
		discard;
	}
	float patch_noise = soft(skin * 70.0);
	float band = smoothstep(0.32, 0.66, mark.r + (patch_noise - 0.5) * 0.35);
	vec3 c = mix(to_light(ginger) * mix(0.82, 1.20, patch_noise), to_light(stripe), band * 0.86);
	c = mix(c, to_light(cream), smoothstep(0.35, 0.65, mark.g + (patch_noise - 0.5) * 0.3));
	c *= mix(0.30, 1.12, shell) * mix(0.82, 1.12, r);
	ALBEDO = to_screen(c);
	ROUGHNESS = 0.78;
	SPECULAR = 0.25;
	RIM = 0.35 * shell;
	RIM_TINT = 0.7;
	BACKLIGHT = c * 0.25 * shell;
}
