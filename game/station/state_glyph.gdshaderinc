// One shape for each state, so that nobody has to tell the colours apart. Used by the beacon and by the plate.
// p: -1 to 1, up is +y. Gives how far inside the shape a point is; > 0 is ink. clock: seconds, 0 holds still.
// 1 working: a ring that runs, 2 needs you: a triangle with a mark, 3 idle: a dash, 4 done: a tick, 5 error: a cross,
// 6 limit: an hourglass, 7 unknown: three dots.
// Not states of an agent, but of its pane: 8 asleep: a moon, 9 a program runs: an arrow, 10 a shell: its prompt, 11 ended: a switch.

float glyph_bar(vec2 p, vec2 a, vec2 b, float w) {
	vec2 d = b - a;
	return w - length(p - a - d * clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0));
}

float glyph_triangle(vec2 p, float r) {
	p.y += 0.12;
	return min(min(p.y + 0.5 * r, dot(p, vec2(0.866, -0.5)) + 0.5 * r), dot(p, vec2(-0.866, -0.5)) + 0.5 * r);
}

float glyph(int which, vec2 p, float clock) {
	if (which == 1) {
		float a = atan(p.y, p.x) - clock * 2.2;
		float ring = min(0.13 - abs(length(p) - 0.66), (abs(mod(a, TAU) - PI) - 0.55) * 0.66);
		return max(ring, 0.24 - length(p));
	}
	if (which == 2) {
		float edge = min(glyph_triangle(p, 0.96), 0.17 - glyph_triangle(p, 0.96));
		float mark = max(glyph_bar(p, vec2(0.0, 0.20), vec2(0.0, -0.10), 0.095), 0.10 - length(p - vec2(0.0, -0.34)));
		return max(edge, mark);
	}
	if (which == 3) { return glyph_bar(p, vec2(-0.45, 0.0), vec2(0.45, 0.0), 0.13); }
	if (which == 4) { return max(glyph_bar(p, vec2(-0.62, -0.02), vec2(-0.18, -0.48), 0.15), glyph_bar(p, vec2(-0.18, -0.48), vec2(0.66, 0.52), 0.15)); }
	if (which == 5) { return max(glyph_bar(p, vec2(-0.55, -0.55), vec2(0.55, 0.55), 0.17), glyph_bar(p, vec2(-0.55, 0.55), vec2(0.55, -0.55), 0.17)); }
	if (which == 6) {
		float body = min(0.62 - abs(p.y), 0.10 + 0.62 * abs(p.y) - abs(p.x) * 0.9);
		float rim = 0.09 - abs(abs(p.y) - 0.70);
		return max(max(min(body, 0.11 - body), min(body, -0.26 - p.y)), min(rim, 0.62 - abs(p.x)));
	}
	if (which == 7) { return 0.17 - min(min(length(p + vec2(0.58, 0.0)), length(p)), length(p - vec2(0.58, 0.0))); }
	if (which == 8) { return min(0.72 - length(p), length(p - vec2(0.34, 0.20)) - 0.58); }
	if (which == 9) { return min(min(p.x + 0.42, dot(p, vec2(-0.5, 0.866)) + 0.36), dot(p, vec2(-0.5, -0.866)) + 0.36); }
	if (which == 10) { return max(max(glyph_bar(p, vec2(-0.66, 0.44), vec2(-0.16, 0.0), 0.12), glyph_bar(p, vec2(-0.66, -0.44), vec2(-0.16, 0.0), 0.12)), glyph_bar(p, vec2(0.14, -0.48), vec2(0.66, -0.48), 0.10)); }
	if (which == 11) { return max(min(0.12 - abs(length(p) - 0.62), abs(p.x) + 0.30 - max(p.y, 0.0)), glyph_bar(p, vec2(0.0, 0.76), vec2(0.0, 0.18), 0.11)); }
	return -1.0;
}
