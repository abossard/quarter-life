shader_type spatial;
// Body, clothes and face. srm: R specular, G roughness, B skin. Skin is soft and warm at the edge of a shadow, eyes are wet, cloth is dull with a soft rim.
// The years are in `life` of each person; what they do to skin and hair is drawn in maps that everybody shares (CharacterAge).
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://core/plain.gdshaderinc"

uniform sampler2D col : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D srm : hint_default_white, filter_linear_mipmap, repeat_disable;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
uniform sampler2D pores : hint_normal, filter_linear_mipmap, repeat_enable;
#endif
uniform vec4 eye_uv = vec4(-1.0);          // centre, radius of the eyeball in the head texture; x < 0: no eyes here
uniform float hard = 0.0;                  // 1 for helmets and tools: no rim, a clean gloss
uniform vec3 tint : source_color = vec3(1.0);

// x grey hair, y fine lines, z folds and spots, w a number of one's own, 0 to 1. x and y below 0: younger than the avatar looks.
instance uniform vec4 life = vec4(0.0);
uniform int ages = 0;                      // 0 does not, 1 a head, 2 a body with bare hands
uniform sampler2D mask : hint_default_black, filter_linear_mipmap, repeat_disable;      // R hair, G skin, B brightness of the hair (root)
uniform sampler2D lines : hint_default_black, filter_linear_mipmap_anisotropic, repeat_disable;     // above the fine ones, below the deep ones
uniform sampler2D shape : hint_default_black, filter_linear, repeat_disable;            // R greys first, G sinks, B swells
uniform sampler2D grain : hint_default_black, filter_linear_mipmap_anisotropic, repeat_enable;   // R spots, G strands, B mottling, A creases
uniform vec4 hands = vec4(0.0, 0.0, 1.0, 1.0);     // place of the right hand in the body texture; the left one mirrors it
uniform vec3 own_hair : source_color = vec3(0.10, 0.07, 0.05);   // of somebody whose avatar is grey already

const vec3 RECT = vec3(0.15, 0.08, 0.70);  // of the lines in the head texture, as in tools/characters/age/lines.py
const float SLOPE = 0.9;
const vec3 GREY = vec3(0.30, 0.59, 0.11);

varying float upward;

void vertex() {
	upward = NORMAL.y;
	if (ages == 1 && life.z > 0.0) {
		vec3 s = textureLod(shape, UV, 0.0).rgb;
		vec3 down = vec3(0.0, -1.0, 0.0) * mat3(MODEL_MATRIX);
		VERTEX += ((down - NORMAL * dot(down, NORMAL)) * s.g * 0.0050 + NORMAL * (s.b * 2.0 - 1.0) * 0.0042) * life.z;
	}
}

#include "hair_grey.gdshaderinc"

void fragment() {
	vec3 c = to_light(texture(col, UV)).rgb * to_light(tint);
	vec3 s = texture(srm, UV).rgb;
	float skin = s.b;
	vec2 to_eye = (UV - eye_uv.xy) / eye_uv.z;
	float eye = eye_uv.x < 0.0 ? 0.0 : 1.0 - smoothstep(0.92, 1.0, max(abs(to_eye.x), abs(to_eye.y)));
	// Everything else in the left bottom corner of the head texture is the mouth and the eye sockets.
	float mouth = eye_uv.x < 0.0 ? 0.0 : (1.0 - eye) * step(UV.x, eye_uv.x - eye_uv.z) * step(eye_uv.y - eye_uv.z * 2.6, UV.y);
	float near = 1.0 - smoothstep(1.2, 3.5, length(VERTEX));

	vec2 relief = texture(nor, UV).rg * 2.0 - 1.0;
	relief /= sqrt(max(1.0 - dot(relief, relief), 0.05));
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	relief += (texture(pores, UV * 9.0).rg - 0.5) * 0.5 * skin * near;
#else
	// No place for one more picture (docs/DESIGN.md, Pictures): the even noise of the strands, read twice, does for pores.
	// The other channels have large blots, and a light from the side shows those as a rash.
	relief += (ages > 0 ? vec2(texture(grain, UV * 9.0).g, texture(grain, UV.yx * 9.0 + 0.37).g) - 0.5 : vec2(0.0)) * 0.14 * skin * near;
#endif
	float worn = 0.0;                      // how much of the roughness of old skin

	if (ages > 0) {
		float fine = max(life.y, 0.0);
		float deep = max(life.z, 0.0);
		vec2 own = vec2(life.w, fract(life.w * 7.31));
		vec4 dust = texture(grain, UV * 2.6 + own);
		float flesh = skin;
		vec3 fold_a = vec3(0.5, 0.5, 0.0);
		vec3 fold_b = vec3(0.5, 0.5, 0.0);
		float side = 1.0;
		float freckled = 1.0;
		if (ages == 1) {
			vec3 who = texture(mask, UV).rgb * vec3((1.0 - eye) * (1.0 - mouth), 1.0, 1.0);
			skin = mix(skin, who.g, 0.8) * (1.0 - who.r);
			flesh = who.g;
			float beard = smoothstep(0.34, 0.37, UV.y) * (1.0 - smoothstep(0.17, 0.20, abs(UV.x - 0.5)));
			// Brows go late, but hair with more hair above it is a fringe.
			float first = max(texture(shape, UV).r, 0.36 * texture(mask, UV - vec2(0.0, 0.034)).r);
			c = turn_grey(c, who.r, who.b, first, dust, life.x, to_light(own_hair), beard);
			// Half of the people have the lines the other way round, or two old faces would show the same ones.
			side = life.w < 0.5 ? 1.0 : -1.0;
			vec2 at = (vec2(side > 0.0 ? UV.x : 1.0 - UV.x, UV.y) - RECT.xy) / RECT.z;
			// The rims of both squares are flat, so nothing of one runs into the other.
			vec2 in_square = vec2(at.x, clamp(at.y, 0.004, 0.996) * 0.5);
			fold_a = texture(lines, in_square).rgb;
			fold_b = texture(lines, in_square + vec2(0.0, 0.5)).rgb;
			freckled = 0.25 + 0.75 * smoothstep(0.05, 0.13, abs(UV.x - 0.5));
			// A face that is older than its owner: the furrows of the avatar fill up and the picture calms down.
			float youth = max(-life.y, 0.0) * flesh;
			relief *= 1.0 - 0.62 * youth;
			c = mix(c, to_light(textureLod(col, UV, 3.2)).rgb * to_light(tint), 0.5 * youth);
		} else {
			vec2 at = (vec2(min(UV.x, 1.0 - UV.x), UV.y) - hands.xy) / hands.zw;
			side = UV.x < 0.5 ? 1.0 : -1.0;
			float on = step(0.0, at.x) * step(0.0, at.y) * step(at.x, 1.0) * step(at.y, 1.0);
			fold_b = mix(fold_b, texture(mask, at).rgb, on);
		}
		vec2 slope = (fold_a.rg * 2.0 - 1.0) * fine * (1.0 + 0.5 * deep) + (fold_b.rg * 2.0 - 1.0) * deep * 1.3;
		relief += slope * vec2(side, 1.0) * SLOPE * flesh;
		float shade = clamp(fold_a.b * fine * (0.55 + 0.25 * deep) + fold_b.b * deep * 0.90, 0.0, 1.0) * flesh;
		c *= mix(vec3(1.0), vec3(0.62, 0.47, 0.42), shade);
		// Paler, blotchy, and spots that come one by one: the brightest places of the map first.
		float light = dot(c, GREY);
		c = mix(c, vec3(light), (0.05 * fine + 0.15 * deep) * flesh);
		c *= 1.0 + (dust.b - 0.5) * vec3(0.10, 0.22, 0.24) * deep * flesh;
		float spot = smoothstep(0.0, 0.16, dust.r - mix(1.0, 0.42, deep)) * freckled;
		c *= mix(vec3(1.0), vec3(0.80, 0.70, 0.62), spot * flesh * (ages == 1 ? 0.75 : 1.2));
		worn = deep * flesh;
		c = mix(c, c * vec3(0.93, 0.89, 0.80), eye * deep);
	}

	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	float cloth = (1.0 - skin) * (1.0 - eye) * (1.0 - hard);
	c *= mix(1.0, 0.55, mouth);
	c *= 1.0 - cloth * smoothstep(0.35, 0.95, dot(c, vec3(0.33))) * 0.42;   // painted white is brighter than any real cloth
	c += c * fresnel * cloth * 0.9;

	// The iris is deep, and the upper lid shades the ball: without both, eyes look lit from inside.
	vec3 ball = mix(c, c * c, 0.75) * mix(1.0, 0.35, smoothstep(0.05, 0.60, upward));
	ALBEDO = to_screen(mix(c, ball, eye));

	// The tangents in the meshes point anywhere, so the directions of the texture come from the picture itself.
	vec3 px = dFdx(VERTEX), py = dFdy(VERTEX);
	vec2 ux = dFdx(UV), uy = dFdy(UV);
	float turn = sign(ux.x * uy.y - ux.y * uy.x);
	vec3 along = (px * uy.y - py * ux.y) * turn;
	vec3 upwards = (px * uy.x - py * ux.x) * turn;       // V runs down the picture
	along = along - NORMAL * dot(along, NORMAL);
	upwards = upwards - NORMAL * dot(upwards, NORMAL);
	// The cornea stands out from the ball. Without it a lamp close by covers half of the eye with a white plate.
	relief = mix(relief, vec2(to_eye.x, -to_eye.y) * 2.4, eye);
	NORMAL = normalize(NORMAL + along * inversesqrt(max(dot(along, along), 1e-20)) * relief.x + upwards * inversesqrt(max(dot(upwards, upwards), 1e-20)) * relief.y);

	float rough = mix(s.g, s.g * 0.6 + 0.1, hard) + worn * 0.07;
	ROUGHNESS = mix(max(rough, 0.47 * skin), 0.11, eye);
	SPECULAR = mix(mix(0.12 + s.r * 0.4, 0.20 + s.r * 0.28, skin), 0.6, eye);
	// The light that skin lets through. Real scattering can hang the engine (docs/DESIGN.md, Performance); this and soft pores come close.
	BACKLIGHT = c * vec3(0.44, 0.19, 0.13) * skin * 0.45;
	// A little of its own light keeps the white of the eye from going black under the lid.
	EMISSION = to_screen(ball * eye * 0.02);
}
