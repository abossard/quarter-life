shader_type spatial;
#include "res://core/plain.gdshaderinc"
// Large masonry and metal of the keep. Triplanar in the world (or in the object, for things that move), with what a plain
// PBR material lacks at this size: patches of tone and damp so that tiles do not repeat, soot under vaults and grime at the
// foot of every wall (storeys are a fixed height, so the shader knows where feet are), and painted hazard stripes.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float recolor = 0.0;      // 1: keep only the texture's light and dark, take the colour from tint
uniform float metres = 2.0;
uniform float bump = 1.0;
uniform float rough = 1.0;
uniform float metallic_add = 0.0;
uniform float grime = 0.0;
uniform float damp = 0.0;         // how much of a floor shines
uniform float macro_amount = 0.35;
uniform float hazard = 0.0;       // width of the stripes in metres, 0 for none
uniform float wear = 0.35;
uniform bool local_space = false;
const float STOREY = 7.0;

varying vec3 pos;
varying vec3 nrm;

void vertex() {
	if (local_space) {
		pos = VERTEX;
		nrm = NORMAL;
	} else {
		pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		nrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	}
}

void fragment() {
	vec3 n = normalize(nrm);
	vec3 w = pow(abs(n), vec3(8.0));
	w /= (w.x + w.y + w.z);
	vec3 p = pos / metres;
	vec2 ux = vec2(p.z * sign(n.x), -p.y);
	vec2 uy = vec2(p.x, p.z * sign(n.y));
	vec2 uz = vec2(-p.x * sign(n.z), -p.y);
	vec2 dxx = dFdx(ux), dyx = dFdy(ux), dxy = dFdx(uy), dyy = dFdy(uy), dxz = dFdx(uz), dyz = dFdy(uz);
	vec3 col = vec3(0.0);
	vec3 orm = vec3(0.0);
	vec3 nw = vec3(0.0);
	// Most surfaces face one axis, so most pixels take one set of samples.
	if (w.x > 0.02) {
		col += to_light(textureGrad(albedo_tex, ux, dxx, dyx)).rgb * w.x;
		orm += textureGrad(orm_tex, ux, dxx, dyx).rgb * w.x;
		vec2 t = textureGrad(normal_tex, ux, dxx, dyx).xy * 2.0 - 1.0;
		nw += vec3(n.x, n.y + t.y * bump, n.z + t.x * bump * sign(n.x)) * w.x;
	}
	if (w.y > 0.02) {
		col += to_light(textureGrad(albedo_tex, uy, dxy, dyy)).rgb * w.y;
		orm += textureGrad(orm_tex, uy, dxy, dyy).rgb * w.y;
		vec2 t = textureGrad(normal_tex, uy, dxy, dyy).xy * 2.0 - 1.0;
		nw += vec3(n.x + t.x * bump, n.y, n.z - t.y * bump * sign(n.y)) * w.y;
	}
	if (w.z > 0.02) {
		col += to_light(textureGrad(albedo_tex, uz, dxz, dyz)).rgb * w.z;
		orm += textureGrad(orm_tex, uz, dxz, dyz).rgb * w.z;
		vec2 t = textureGrad(normal_tex, uz, dxz, dyz).xy * 2.0 - 1.0;
		nw += vec3(n.x - t.x * bump * sign(n.z), n.y + t.y * bump, n.z) * w.z;
	}
	float lum = dot(col, vec3(0.3, 0.55, 0.15));
	col = mix(col * to_light(tint), clamp(lum * 1.7, 0.25, 1.35) * to_light(tint), recolor);

	vec2 mu = w.y > 0.5 ? pos.xz : (w.x > w.z ? pos.zy : pos.xy);
	float m1 = texture(macro_tex, mu * 0.071).r;
	float m2 = texture(macro_tex, mu * 0.31 + 0.37).r;
	float macro = mix(m1, m2, 0.35);
	col *= 1.0 + (macro - 0.5) * 2.0 * macro_amount;
	float r = orm.g * rough;

	if (hazard > 0.0) {
		float s = fract((pos.x + pos.y + pos.z) / (hazard * 2.0));
		float edge = fwidth(pos.x + pos.y + pos.z) / (hazard * 2.0) + 0.004;
		float band = smoothstep(0.0, edge, s) - smoothstep(0.5, 0.5 + edge, s);
		vec3 paint = mix(vec3(0.018, 0.018, 0.02), vec3(0.95, 0.34, 0.03), band);
		float worn = smoothstep(wear, wear - 0.12, m2 * 0.75 + lum * 0.25);
		col = mix(paint * (0.65 + lum * 0.5), col, worn);
		r = mix(0.55, r, worn);
	}
	if (grime > 0.0) {
		float h = mod(pos.y + 0.02, STOREY);
		float foot = (1.0 - smoothstep(0.0, 0.9 + macro * 0.9, h)) * (1.0 - w.y);
		float soot = smoothstep(4.2, 6.6, h) * (0.5 + macro * 0.5);
		col *= 1.0 - grime * (0.55 * foot + 0.45 * soot);
		col = mix(col, col * vec3(0.72, 0.86, 0.62), foot * grime * 0.5);
		r = mix(r, 0.45, foot * grime * 0.4 * m2);
	}
	if (damp > 0.0) {
		float wet = smoothstep(0.52, 0.72, macro) * damp * w.y;
		r = mix(r, 0.14, wet);
		col *= 1.0 - 0.45 * wet;
		nw = mix(nw, n, wet * 0.8);
	}
	ALBEDO = to_screen(col);
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.3;
	ROUGHNESS = clamp(r, 0.05, 1.0);
	METALLIC = clamp(orm.b + metallic_add, 0.0, 1.0);
	SPECULAR = 0.4;
	nw = normalize(nw);
	NORMAL = normalize(local_space ? (VIEW_MATRIX * vec4(MODEL_NORMAL_MATRIX * nw, 0.0)).xyz : (VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
