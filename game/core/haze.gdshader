shader_type spatial;
// Light in the mist round one lamp, for the renderer that has no mist: what a ray through the air would collect of a light
// that fades with the square of the distance. Drawn on the far side of a ball, or of a cone for a spot, up to the first wall.
render_mode unshaded, blend_add, depth_test_disabled, depth_draw_never, cull_front, shadows_disabled, fog_disabled;
#include "res://core/plain.gdshaderinc"

uniform vec3 air = vec3(0.004);     // how thick the mist is, times its colour
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;

varying flat vec3 centre;      // of the lamp, seen from the eye
varying flat vec3 axis;        // where a spot looks
varying flat vec2 form;        // how far it reaches, and the cosine of its angle; 2 for a lamp that shines all round
varying flat vec3 shine;

void vertex() {
	centre = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	axis = normalize((VIEW_MATRIX * vec4(-MODEL_MATRIX[2].xyz, 0.0)).xyz);
	form = vec2(length(MODEL_MATRIX[2].xyz), INSTANCE_CUSTOM.x);
	shine = COLOR.rgb * INSTANCE_CUSTOM.y;
}

void fragment() {
	vec3 ray = normalize(VERTEX);
	float wall = metres_to(texture(depth_texture, SCREEN_UV).x, SCREEN_UV, INV_PROJECTION_MATRIX) / -ray.z;
	float reach = form.x;
	float b = dot(centre, ray);
	float off = dot(centre, centre) - b * b;
	float half_chord = sqrt(max(reach * reach - off, 0.0));
	float from = max(b - half_chord, 0.05);
	float to = min(b + half_chord, wall);
	float soft = 1.0;
	if (form.y < 1.5) {
		// The part of the ray inside the cone.
		float k = form.y * form.y;
		float da = dot(ray, axis);
		float ca = -dot(centre, axis);
		float qa = da * da - k;
		float qb = da * ca + b * k;
		float qc = ca * ca - dot(centre, centre) * k;
		float root = qb * qb - qa * qc;
		if (root <= 0.0) {
			discard;
		}
		root = sqrt(root);
		float t1 = (-qb - root) / qa;
		float t2 = (-qb + root) / qa;
		if (qa < 0.0) {
			from = max(from, min(t1, t2));
			to = min(to, max(t1, t2));
		} else if (da > 0.0) {
			from = max(from, max(t1, t2));
		} else {
			to = min(to, min(t1, t2));
		}
		vec3 middle = ray * (from + to) * 0.5 - centre;
		float straight = dot(middle, axis) / max(length(middle), 0.001);
		soft = smoothstep(form.y, mix(form.y, 1.0, 0.75), straight);
	}
	if (to <= from) {
		discard;
	}
	// A lamp is no point, and the glare of its nearest air is the business of the glow.
	float h = sqrt(max(off, 0.0) + 0.2);
	float light = (atan((to - b) / h) - atan((from - b) / h)) / h - (to - from) / (reach * reach);
	vec3 mist = shine * air * max(light, 0.0) * soft;
	// The tone mapping of the others takes some of the colour out of light that lies over something.
	ALBEDO = added(mix(vec3(dot(mist, vec3(0.2126, 0.7152, 0.0722))), mist, 0.7), FRAGCOORD.xy);
}
