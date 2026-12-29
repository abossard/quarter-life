shader_type spatial;
// The printed card on the lanyard. The words on it are labels; bands, team sign, border and gloss are drawn here.
render_mode specular_schlick_ggx;
#include "res://core/plain.gdshaderinc"

uniform vec3 paint : source_color = vec3(0.85, 0.47, 0.34);
uniform vec3 team : source_color = vec3(0.1);
uniform int sign = -1;                  // -1 no team, else one of six shapes
uniform float aspect = 1.33;            // width by height

varying vec3 local_normal;

const vec3 DARK = vec3(0.012, 0.014, 0.018);
const vec3 BONE = vec3(0.78, 0.70, 0.56);

void vertex() {
	local_normal = NORMAL;
}

float ngon(vec2 p, float n, float r) {
	float a = atan(p.x, p.y);
	float k = 6.28318 / n;
	return cos(floor(0.5 + a / k) * k - a) * length(p) - r;
}

float shape(vec2 p, int kind) {
	if (kind == 0) return length(p) - 0.36;
	if (kind == 1) return ngon(p + vec2(0.0, 0.08), 3.0, 0.23);
	if (kind == 2) return max(abs(p.x), abs(p.y)) - 0.31;
	if (kind == 3) return (abs(p.x) + abs(p.y)) - 0.44;
	if (kind == 4) return min(max(abs(p.x) - 0.13, abs(p.y) - 0.40), max(abs(p.y) - 0.13, abs(p.x) - 0.40));
	return ngon(p, 6.0, 0.35);
}

float cover(float d) {
	return clamp(0.5 - d / max(fwidth(d), 0.0001), 0.0, 1.0);
}

void fragment() {
	vec2 p = vec2(UV.x * aspect, UV.y);          // top left is 0,0
	vec3 c = to_light(paint) * (1.0 - 0.10 * UV.y);
	// Fine guilloche lines, as on a pass that somebody was proud of.
	float wave = sin((p.y + 0.02 * sin(p.x * 17.0)) * 190.0);
	c *= 1.0 - 0.07 * smoothstep(0.2, 0.9, wave) * (1.0 - smoothstep(0.6, 1.8, fwidth(p.y * 190.0)));
	vec3 foot = sign < 0 ? DARK : to_light(team);
	c = mix(c, DARK, cover(p.y - 0.215));
	c = mix(c, foot, cover(0.755 - p.y));
	if (sign >= 0) {
		vec2 q = (p - vec2(0.155, 0.872)) / 0.20;
		c = mix(c, DARK, cover(shape(q * vec2(1.0, -1.0), sign) * 0.2));
	}
	// The mark of the place: a ring in the head band.
	vec2 m = p - vec2(0.135, 0.112);
	c = mix(c, vec3(1.0, 0.25, 0.012), cover(abs(length(m) - 0.070) - 0.008));
	// Slot for the clip.
	vec2 s = abs(p - vec2(aspect * 0.5, 0.055)) - vec2(0.085, 0.008);
	c = mix(c, vec3(0.002), cover(length(max(s, 0.0)) + min(max(s.x, s.y), 0.0) - 0.012));
	vec2 e = min(p, vec2(aspect, 1.0) - p);
	c = mix(c, BONE, cover(min(e.x, e.y) - 0.017));
	float front = step(0.5, local_normal.z);
	ALBEDO = to_screen(mix(mix(BONE * 0.8, DARK, step(0.12, UV.y) * step(UV.y, 0.30)), c, front));
	ROUGHNESS = 0.30;
	SPECULAR = 0.5;
	CLEARCOAT = 0.4;
	CLEARCOAT_ROUGHNESS = 0.12;
	EMISSION = to_screen(c * 0.05 * front);                 // the print is a little brighter than the dark around it
}
