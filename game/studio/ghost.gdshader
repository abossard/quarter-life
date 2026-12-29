shader_type spatial;
// A thing that is not there yet: a lantern slide of it, thrown into the room. One that fits is calm light; one that does not
// is striped, so that nobody has to tell green from red.
render_mode unshaded, blend_add, depth_draw_opaque, cull_back, shadows_disabled, fog_disabled;

uniform vec3 tint : source_color = vec3(0.35, 1.0, 0.75);
uniform float wrong = 0.0;
uniform float still = 0.0;
uniform sampler2D picture : source_color, hint_default_white;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	float rows = 0.72 + 0.28 * sin(world.y * 190.0 - TIME * 5.0 * (1.0 - still));
	float grey = dot(texture(picture, UV).rgb, vec3(0.3, 0.6, 0.1));
	float stripes = smoothstep(0.35, 0.5, abs(fract((world.x + world.y + world.z) * 5.0) - 0.5) * 2.0);
	float body = (0.16 + grey * 0.55) * rows + edge * 1.1;
	ALBEDO = tint * mix(body, body * 0.45 + stripes * 0.5, wrong);
	ALPHA = 0.92;
}
