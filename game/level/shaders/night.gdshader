shader_type sky;
// The night over the moor: stars and haze of a photographed sky, graded to the blue of the keep, with a moon that has a disc.
uniform sampler2D panorama : source_color, filter_linear, repeat_enable;
uniform vec3 zenith : source_color = vec3(0.07, 0.09, 0.14);
uniform vec3 horizon : source_color = vec3(0.19, 0.25, 0.35);
uniform vec3 moon_dir = vec3(0.6, 0.45, -0.7);
uniform vec3 moon_color : source_color = vec3(0.82, 0.90, 1.0);

void sky() {
	vec3 c = texture(panorama, SKY_COORDS).rgb;
	float l = dot(c, vec3(0.3, 0.55, 0.15));
	float up = clamp(EYEDIR.y, 0.0, 1.0);
	vec3 base = mix(horizon, zenith, pow(up, 0.45));
	// The photograph gives clouds and the band of the galaxy as light and dark, and its stars.
	vec3 out_color = base * clamp(0.42 + l * 4.0, 0.42, 1.5);
	out_color += max(c - vec3(0.24), vec3(0.0)) * 3.4 * smoothstep(0.1, 0.45, up);
	float d = distance(EYEDIR, normalize(moon_dir));
	float disc = smoothstep(0.026, 0.0235, d);
	out_color += moon_color * (disc * 5.0 + 0.28 * exp(-d * 9.0) + 0.5 * exp(-d * 38.0));
	COLOR = out_color;
}
