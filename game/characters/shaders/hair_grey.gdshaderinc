// Hair that greys strand by strand. Shared by heads, which have hair and skin in one picture, and by cut-out strips of hair.

// hair: how much of this place is hair. bright: root of its mean brightness round about. first: where grey starts, 0 to 1.
// dust: the shared grain. grey: 0 none, 1 all white, below 0 the other way: back to the hair of younger days.
// thin: 1 for a beard, which is short and lets the skin through, as brows do.
vec3 turn_grey(vec3 c, float hair, float bright, float first, vec4 dust, float grey, vec3 young, float thin) {
	float mean = max(bright * bright, 0.004);
	float strand = clamp(dot(c, vec3(0.30, 0.59, 0.11)) / mean, 0.12, 2.6);   // lighter or darker than its neighbours
	if (grey < 0.0) {
		return mix(c, young * pow(strand, 0.75), hair * min(-grey, 1.0));
	}
	// Whole strands turn, the light ones first, and at the temples sooner than elsewhere. The down along the hairline stays.
	float brow = 1.0 - smoothstep(0.10, 0.24, first);
	thin = max(thin, brow);
	strand = clamp(strand, mix(0.48, 0.28, thin), 1.9);
	float ready = first * 0.62 + (dust.g - 0.5) * 0.42 + (dust.b - 0.5) * 0.14 + log2(strand) * 0.10 + 0.10;
	float turned = smoothstep(0.0, 0.75, grey * 1.75 - 1.0 + clamp(ready, 0.0, 1.0)) * smoothstep(0.30, 0.95, hair) * mix(1.0, hair, thin);
	float late = smoothstep(0.50, 1.0, grey);
	float level = max(mix(0.115, 0.30, late) * mix(1.0, 0.78, thin) * mix(1.0, 0.65, brow), min(mean * 1.05, 0.34));
	vec3 silver = mix(vec3(0.98, 0.985, 0.98), vec3(1.0, 0.97, 0.93), thin) * level * pow(strand, 0.80);
	return mix(c, min(silver, vec3(0.62)), turned * mix(1.0, 0.66, thin));
}
