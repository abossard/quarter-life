shader_type canvas_item;
// The visor itself: a dark rim, a faint reflection along its edge and a touch of dust. Almost nothing in the middle.

uniform vec2 view_size = vec2(1600.0, 900.0);
uniform vec4 tint : source_color = vec4(1.0, 0.65, 0.23, 1.0);
uniform float alarm = 0.0;      // red pulse at the rim when someone waits for you
uniform float amount = 1.0;
uniform float marks = 1.0;      // the marks are lit
uniform vec3 title = vec3(0.0); // half the width of the entrance title, its height on the canvas, its strength

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }

// The glass is tinted behind the marks. One does not see it in the dark, and in front of a light wall they stay readable.
float tinted(vec2 at, vec2 middle, vec2 reach, float soft) {
	return 1.0 - smoothstep(0.0, soft, length(max(abs(at - middle) - reach, 0.0)));
}

void fragment() {
	vec2 at = UV * view_size;
	float patches = tinted(at, vec2(190.0, 58.0), vec2(120.0, 16.0), 110.0);
	patches = max(patches, tinted(at, vec2(view_size.x * 0.5, 56.0), vec2(270.0, 22.0), 100.0));
	patches = max(patches, tinted(at, vec2(200.0, view_size.y - 66.0), vec2(150.0, 26.0), 110.0));
	patches = max(patches, tinted(at, vec2(view_size.x - 215.0, view_size.y - 80.0), vec2(170.0, 48.0), 110.0));
	patches = max(patches, tinted(at, vec2(view_size.x * 0.5, title.y), vec2(title.x, 34.0), 130.0) * title.z) * marks;
	vec2 p = UV * 2.0 - 1.0;
	vec2 q = abs(p);
	float edge = pow(pow(q.x, 5.0) + pow(q.y, 5.0), 0.2);          // a rounded box: 1 at the edge
	float rim = smoothstep(0.86, 1.09, edge);
	float line = exp(-pow((edge - 0.985) / 0.0045, 2.0));
	float gleam = line * (0.10 + 0.55 * pow(max(0.0, sin(atan(p.y, p.x) * 2.0 + 0.7)), 6.0));
	float streak = smoothstep(0.35, 0.0, abs(p.x * 0.9 + p.y * 0.55 + 0.95)) * smoothstep(0.55, 1.0, edge) * 0.05;
	float dust = step(0.9985, hash(floor(UV * view_size / 3.0))) * 0.05 * smoothstep(0.2, 1.0, edge);
	vec3 light = tint.rgb * (gleam * 0.55 + streak + dust);
	vec3 warn = vec3(1.0, 0.25, 0.05) * alarm * smoothstep(0.80, 1.02, edge) * 0.30;
	float dark = 1.0 - (1.0 - rim * 0.46) * (1.0 - patches * 0.58);
	float a = clamp(dark + gleam * 0.5 + streak + dust + alarm * smoothstep(0.80, 1.02, edge) * 0.25, 0.0, 1.0) * amount;
	COLOR = vec4((light + warn) / max(a, 0.001), a);
}
