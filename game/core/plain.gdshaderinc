// What a shader must know about the renderer of browsers (OpenGL, "Compatibility"). The other renderers get what they always had.
//
// It keeps everything in the curve of a screen: a colour of a uniform or of a picture (source_color) comes in like that, and
// ALBEDO and EMISSION are taken like that. A shader that mixes, compares or adds colours, or makes them brighter than white,
// would look different there. So: to_light() round every colour that comes in, to_screen() round what goes out.

#if CURRENT_RENDERER == RENDERER_COMPATIBILITY

vec3 to_light(vec3 c) {
	return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);
}

vec4 to_light(vec4 c) {
	return vec4(to_light(c.rgb), c.a);
}

vec3 to_screen(vec3 light) {
	return max(pow(max(light, vec3(0.0)), vec3(0.416666667)) * 1.055 - 0.055, light * 12.92 * step(light, vec3(0.0031308)));
}

// For ALBEDO of a thing that adds its light (blend_add). Pictures are added there as a screen shows them, after the tone
// mapping, where the light of a flame over a dark wall would come out several times too bright. This curve gives what the other
// renderers show over a wall of usual darkness. The noise hides the steps between the few shades there are for the dark.
vec3 added(vec3 light, vec2 pixel) {
	vec3 u = pow(max(light, vec3(0.0)), vec3(0.65));
	vec3 more = u / (0.92 * u + 0.747);
	more += (fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715)))) - 0.5) / 128.0 * smoothstep(0.0, 0.02, more);
	return max(more, vec3(0.0));
}

vec4 on_screen(vec2 uv, float depth) {
	return vec4(vec3(uv, depth) * 2.0 - 1.0, 1.0);
}

#else

vec3 to_light(vec3 c) {
	return c;
}

vec4 to_light(vec4 c) {
	return c;
}

vec3 to_screen(vec3 light) {
	return light;
}

vec3 added(vec3 light, vec2 pixel) {
	return light;
}

vec4 on_screen(vec2 uv, float depth) {
	return vec4(uv * 2.0 - 1.0, depth, 1.0);
}

#endif

// Metres from the eye to what a pixel shows, along the axis of the view. depth comes from hint_depth_texture.
float metres_to(float depth, vec2 uv, mat4 back) {
	vec4 at = back * on_screen(uv, depth);
	return -at.z / at.w;
}
