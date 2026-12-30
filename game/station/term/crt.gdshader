shader_type spatial;
render_mode specular_schlick_ggx;
#include "res://core/plain.gdshaderinc"
// The glass of a CRT. Reads a pane as cells (see TermGrid) and draws it at any size: glyphs near, a thumbnail far away.

uniform sampler2D cells : filter_nearest, repeat_disable;
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
uniform sampler2DArray atlas : filter_linear_mipmap_anisotropic, repeat_disable;
#else
// Not every OpenGL keeps to the slopes that a shader gives when it samples along them: hairlines then run round all cells.
uniform sampler2DArray atlas : filter_linear_mipmap, repeat_disable;
#endif
uniform sampler2D thumb : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D warm : hint_default_black, filter_nearest, repeat_disable;      // a texel for each row: 1 where a line was just written
uniform float fresh = 0.0;                    // what is left of that by now, see TermGrid.glow_left()
uniform sampler2D mark : filter_linear_mipmap, repeat_disable;
uniform vec2 grid = vec2(80.0, 24.0);
uniform vec2 fit = vec2(0.95, 0.93);          // part of the glass that the pane takes
uniform vec2 cursor = vec2(-1.0);
uniform vec3 phosphor : source_color = vec3(0.86, 0.9, 0.93);
uniform int mode = 1;                         // 0 pane, 1 screen saver, 2 no carrier
uniform float power : hint_range(0.0, 1.0) = 1.0;
uniform float level = 1.0;                    // brightness; a dormant shell is lower
uniform float reading = 0.0;                  // 1 while someone reads this screen full size: calm picture
uniform float calm = 0.0;                     // 1: no snow that dances, no hum, no blinking
uniform float seed = 0.0;
uniform float aspect = 1.385;

const vec2 CELL = vec2(27.0, 59.0);
const vec2 SLOT = vec2(32.0, 64.0);
const float LAYER = 512.0;

varying vec3 world_normal;

void vertex() {
	world_normal = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

vec3 lin(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec3 static_noise(vec2 uv) {
	float tick = floor(TIME * 18.0 * (1.0 - calm));
	float tear = step(0.985, hash(vec2(floor(uv.y * 40.0), tick))) * 0.05;
	vec2 q = floor((uv + vec2(tear, 0.0)) * vec2(230.0, 170.0));
	float n = hash(q + vec2(mod(tick, 97.0) * 1.37, seed * 7.0));
	float bar = smoothstep(0.0, 0.25, abs(fract(uv.y * 0.8 + TIME * 0.21 * (1.0 - calm)) - 0.5));
	return vec3(0.75, 0.86, 1.0) * n * n * mix(0.16, 0.42, bar);
}

vec3 pane(vec2 uv, out float ink_level) {
	vec2 p = (uv - 0.5) / fit + 0.5;
	vec2 g = p * grid;
	vec2 gx = dFdx(g);
	vec2 gy = dFdy(g);
	ink_level = 0.0;
	vec2 spread = fwidth(p) * 0.7;
	vec2 inside = smoothstep(-spread, spread, p) * smoothstep(-spread, spread, 1.0 - p);
	float mask = inside.x * inside.y;
	vec2 c = clamp(floor(g), vec2(0.0), grid - 1.0);
	vec2 f = clamp(g - c, 0.0, 1.0);
	vec4 a = texelFetch(cells, ivec2(c), 0);
	vec4 b = texelFetch(cells, ivec2(c + vec2(0.0, grid.y)), 0);
	int high = int(b.a * 255.0 + 0.5);
	int slot = int(a.a * 255.0 + 0.5) + (high & 31) * 256;
	int flags = high >> 5;
	float per_px = max(length(gx), length(gy) * 0.46);           // cells for each pixel
	float lod = max(0.0, log2(per_px * CELL.x));
	vec2 edge = vec2(0.5 * exp2(min(lod, 4.0)));
	vec2 at = clamp(f * CELL + 2.0, edge, SLOT - edge);
	vec2 corner = vec2(float(slot % 128 % 16), float(slot % 128 / 16)) * SLOT;
	vec3 place = vec3((corner + at) / LAYER, float(slot / 128));
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	vec2 k = CELL / LAYER * 0.8;
	float ink = textureGrad(atlas, place, gx * k, gy * k).r;
#else
	// From the side a letter is narrow, and half way between its two sizes it stays sharp enough and does not crawl.
	float narrow = max(min(length(gx), length(gy) * 0.46), per_px * 0.25);
	float ink = textureLod(atlas, place, max(0.0, 0.5 * log2(per_px * narrow * CELL.x * CELL.x) - 0.3)).r;
#endif
	// Seen from the room a letter is a few pixels, and its strokes are thinner than one of them. Without help the eye gets the grey mean
	// of light and dark glass. Whoever reads close by, or full size, gets the letters as they are.
	float alive = 1.0 - reading;
	float tiny = smoothstep(0.07, 0.40, per_px) * alive;
	ink = mix(ink, pow(ink, 0.62), tiny);
	if ((flags & 1) == 1) { ink = max(ink, step(0.87, f.y) * step(f.y, 0.92)); }
	if ((flags & 2) == 2) { ink = max(ink, step(0.5, f.y) * step(f.y, 0.55)); }
	vec3 fg = lin(a.rgb);
	vec3 bg = lin(b.rgb);
	// From across the room the cursor is still a dot that one can see.
	vec2 reach = max(vec2(0.5), 1.4 * vec2(length(vec2(gx.x, gy.x)), length(vec2(gx.y, gy.y))));
	bool here = cursor.x >= 0.0 && all(lessThanEqual(abs(g - cursor - 0.5), reach));
	float on = max(smoothstep(0.42, 0.48, abs(fract(TIME * 0.55 + seed) - 0.5) + 0.22) * (1.0 - reading * 0.15), calm);
	if (here) {
		fg = mix(fg, bg, on);
		bg = mix(bg, to_light(phosphor), on);
	}
	vec3 near = mix(bg, fg, ink);
	vec3 far = to_light(textureLod(thumb, p, max(0.0, log2(per_px * 1.2)))).rgb;
	// While the rows are two pixels apart or more, each is a line of light with dark glass between it and the next.
	float rows = smoothstep(0.55, 0.30, length(vec2(gx.y, gy.y)));
	far *= mix(1.0, 0.45 + smoothstep(0.5, 0.18, abs(f.y - 0.5)), rows * smoothstep(0.005, 0.04, max(far.r, max(far.g, far.b))));
	if (here) { far = mix(far, bg, 0.8); }
	vec3 col = mix(far, near, smoothstep(1.5, 3.4, 1.0 / per_px)) * (1.0 + 1.4 * tiny);
	// What was just written is the brightest on the glass, and cools down in a second or two.
	float heat = texelFetch(warm, ivec2(0, int(c.y)), 0).r * fresh * alive * (1.0 - calm);
	col *= 1.0 + 1.3 * heat;
	// Light that the phosphor spreads into the glass around the letters: close to them, and wide.
	vec3 haze = to_light(textureLod(thumb, p, 0.6)).rgb * 0.06 + to_light(textureLod(thumb, p, 2.6)).rgb * mix(0.05, 0.16, alive);
	haze += to_light(textureLod(thumb, p, 4.0)).rgb * 0.22 * alive;
	// The cursor is a lamp: one sees across the room that a machine waits or works.
	vec2 off = (g - cursor - 0.5) * vec2(0.46, 1.0);
	haze += to_light(phosphor) * 0.16 * exp(-dot(off, off) * 0.22) * on * alive * step(0.0, cursor.x);
	return (col + haze * (1.0 + heat)) * mask;
}

vec3 saver(vec2 uv) {
	vec3 sum = vec3(0.0);
	vec2 q = (uv - 0.5) * vec2(aspect, 1.0);
	for (int i = 0; i < 3; i++) {
		float t = TIME * 0.11 + seed * 6.0 - float(i) * 0.05;
		vec2 o = vec2(sin(t * 1.7) * (aspect * 0.5 - 0.27), sin(t * 2.3 + 1.0) * 0.23);
		vec2 d = q - o;
		float r = length(d);
		float w = fwidth(r) + 0.0015;
		float ring = 1.0 - smoothstep(0.0085, 0.0085 + w * 1.5, abs(r - 0.195));
		vec2 m = d / 0.27 + 0.5;
		float quarter = all(greaterThan(m, vec2(0.0))) && all(lessThan(m, vec2(1.0))) ? texture(mark, m).r : 0.0;
		float ghost = i == 0 ? 1.0 : 0.05 / float(i);
		float halo = exp(-abs(r - 0.195) * 20.0) * 0.055 + exp(-r * 8.0) * 0.05;
		sum += vec3(1.0, 0.25, 0.013) * (max(ring, quarter) + halo) * ghost;
	}
	float rule = smoothstep(0.012, 0.0, abs(fract(uv.y * 14.0) - 0.5) * fwidth(uv.y * 14.0) + abs(fract(uv.y * 14.0) - 0.5) * 0.02);
	// It sleeps like the one in front of it: low light that breathes.
	float breath = 0.58 + 0.12 * sin(TIME * 1.25 + seed * 6.0) * (1.0 - calm);
	return (sum + vec3(0.02, 0.006, 0.001) * (0.5 + 0.5 * rule)) * breath;
}

void fragment() {
	vec2 uv = UV;
	// Switching on: a dot becomes a line, the line opens. Switching off runs the other way.
	float open_x = smoothstep(0.02, 0.32, power);
	float open_y = smoothstep(0.3, 0.72, power);
	vec2 scale = vec2(max(open_x, 0.004), max(open_y, 0.006));
	vec2 raster = (uv - 0.5) / scale + 0.5;
	float lit = step(abs(raster.x - 0.5), 0.5) * step(abs(raster.y - 0.5), 0.5) * step(0.01, power);

	vec3 col = vec3(0.0);
	float ink = 0.0;
	if (lit > 0.5) {
		if (mode == 1) {
			col = saver(raster);
		} else {
			col = pane(raster, ink);
			if (mode == 2) {
				vec3 snow = static_noise(raster);
				// The snow keeps away from the letters.
				vec3 near = to_light(textureLod(thumb, (raster - 0.5) / fit + 0.5, 1.7)).rgb;
				float words = smoothstep(0.012, 0.07, max(near.r, max(near.g, near.b)));
				col = max(col * 1.5, snow * 0.8 * (1.0 - 0.93 * words));
			}
		}
		// Black level of a tube that is on: a breath of its own colour, deepest in the middle. Pale phosphor gives it a cold blue, never grey.
		vec3 hue = to_light(phosphor);
		hue -= 0.93 * min(hue.r, min(hue.g, hue.b));
		vec2 q = uv * 2.0 - 1.0;
		col += hue / max(hue.r, max(hue.g, hue.b)) * mix(0.032, 0.026, smoothstep(0.6, 1.0, level)) * (1.0 - 0.75 * smoothstep(0.0, 1.7, dot(q, q))) * (1.0 - 0.6 * reading) * (mode == 1 ? 0.0 : 1.0);
	}
	float lines = 230.0;
	float per_line = 1.0 / max(fwidth(uv.y) * lines, 1e-4);
	float scan = 0.5 + 0.5 * cos(uv.y * lines * TAU);
	col *= 1.0 - scan * 0.3 * smoothstep(2.0, 4.5, per_line) * (1.0 - reading * 0.6);
	float triads = 420.0;
	float per_triad = 1.0 / max(fwidth(uv.x) * triads, 1e-4);
	vec3 stripe = 0.72 + 0.56 * smoothstep(0.25, 0.75, 0.5 + 0.5 * cos((uv.x * triads + vec3(0.0, 0.333, 0.667)) * TAU));
	col *= mix(vec3(1.0), stripe, smoothstep(4.0, 8.0, per_triad) * 0.8 * (1.0 - reading));
	float hum = 0.09 * smoothstep(0.16, 0.0, abs(fract(uv.y + TIME * 0.13 + seed) - 0.5));
	float flicker = 0.02 * sin(TIME * 47.0 + seed * 9.0) * sin(TIME * 5.3 + seed);
	col *= 1.0 + (hum + flicker) * (1.0 - reading) * (1.0 - calm);
	vec2 v = uv * 2.0 - 1.0;
	col *= 1.0 - 0.34 * pow(max(abs(v.x), abs(v.y)), 7.0) - 0.12 * dot(v, v) * (1.0 - reading);
	float squeeze = 1.0 - open_y;
	col = mix(col, vec3(0.85, 0.95, 1.0) * lit * (1.6 + 3.0 * squeeze), squeeze * step(0.01, power));
	col *= 1.0 + 1.3 * smoothstep(0.72, 0.8, power) * (1.0 - smoothstep(0.8, 1.0, power));

	// The room in the curved glass: a tall window with bars on one side, a warm lamp on the other.
	vec3 view = normalize(VIEW);
	vec3 r = normalize((INV_VIEW_MATRIX * vec4(reflect(-view, NORMAL), 0.0)).xyz);
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), world_normal + vec3(1e-4)));
	float az = dot(r, side);
	vec2 win = vec2((az + 0.36) / 0.13, (r.y - 0.24) / 0.2);
	float arch = 1.0 - smoothstep(0.92, 1.0, max(abs(win.x), win.y > 0.35 ? length(vec2(win.x, (win.y - 0.35) / 0.65)) : -win.y));
	float bars = smoothstep(0.03, 0.09, abs(win.x)) * smoothstep(0.04, 0.1, abs(fract(win.y * 1.5 + 0.2) - 0.5));
	float lamp = exp(-60.0 * (pow(az - 0.42, 2.0) + pow(r.y - 0.32, 2.0)));
	float rim = 0.045 + 0.95 * pow(1.0 - clamp(dot(view, NORMAL), 0.0, 1.0), 5.0);
	vec3 room = vec3(0.16, 0.24, 0.4) * arch * bars * 0.9 + vec3(1.0, 0.55, 0.22) * lamp * 1.4 + vec3(0.02, 0.028, 0.045);

	ALBEDO = to_screen(vec3(0.012, 0.014, 0.015));
	ROUGHNESS = 0.14;
	SPECULAR = 0.55 * (1.0 - reading * 0.85);
	EMISSION = to_screen(col * level * mix(1.75, 1.3, reading) + room * rim * (1.0 - reading * 0.85));
}
