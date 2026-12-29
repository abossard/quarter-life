shader_type spatial;
render_mode cull_disabled;
#include "res://core/plain.gdshaderinc"
// Index cards. INSTANCE_CUSTOM: rgb the colour of who has it, a: how old the paper is.
varying flat vec4 who;

void vertex() { who = INSTANCE_CUSTOM; }

void fragment() {
	vec2 m = UV * vec2(0.575, 0.205);        // metres
	vec3 paper = mix(vec3(0.80, 0.74, 0.60), vec3(0.86, 0.82, 0.71), who.a);
	float rule = smoothstep(0.0014, 0.0004, abs(mod(m.y - 0.034, 0.046) - 0.023)) * step(0.05, m.y);
	paper = mix(paper, vec3(0.38, 0.52, 0.66), rule * 0.35);
	// A band in the colour of the one who has it, with a white line below.
	float band = step(m.y, 0.0145);
	paper = mix(paper, who.rgb, band * 0.92);
	float edge = min(min(m.x, 0.575 - m.x), min(m.y, 0.205 - m.y));
	paper *= 0.80 + 0.20 * smoothstep(0.0, 0.006, edge);
	paper *= 0.94 + 0.06 * sin(m.x * 31.0 + who.a * 40.0) * sin(m.y * 47.0 + who.a * 17.0);
	ALBEDO = paper;
	ROUGHNESS = 0.94;
	SPECULAR = 0.2;
	EMISSION = to_screen(paper * 0.14);                 // to be read in a dark hall as well
	if (!FRONT_FACING) { NORMAL = -NORMAL; ALBEDO = vec3(0.7, 0.65, 0.54); }
	ALBEDO = to_screen(ALBEDO);
}
