shader_type spatial;
render_mode cull_back;
#include "res://core/plain.gdshaderinc"
// A coiled telephone cord. The mesh holds only (place along the cord, angle round the wire);
// the shape comes from twelve points that DeskPhone moves.

const int N = 12;
uniform vec3 p[N];            // points of the cord
uniform vec3 side[N];         // a normal at each point, carried along without twist
uniform float radius = 0.0062;
uniform float turns = 38.0;
uniform float wire = 0.00185;
uniform vec3 colour : source_color = vec3(0.05);

vec3 spline(float t, out vec3 tangent, out vec3 normal) {
	float f = clamp(t, 0.0, 1.0) * float(N - 1);
	int i = min(int(f), N - 2);
	float u = f - float(i);
	vec3 a = p[max(i - 1, 0)], b = p[i], c = p[i + 1], d = p[min(i + 2, N - 1)];
	tangent = normalize(0.5 * ((c - a) + 2.0 * (2.0 * a - 5.0 * b + 4.0 * c - d) * u + 3.0 * (3.0 * b - a - 3.0 * c + d) * u * u) + vec3(1e-6));
	normal = normalize(mix(side[i], side[i + 1], u));
	normal = normalize(normal - tangent * dot(normal, tangent));
	return 0.5 * (2.0 * b + (c - a) * u + (2.0 * a - 5.0 * b + 4.0 * c - d) * u * u + (3.0 * b - a - 3.0 * c + d) * u * u * u);
}

void vertex() {
	float t = UV.x;
	vec3 tangent, n;
	vec3 c = spline(t, tangent, n);
	vec3 b = cross(tangent, n);
	float w = t * turns * TAU;
	float taper = smoothstep(0.0, 0.05, t) * smoothstep(1.0, 0.95, t);
	float r = radius * taper;
	vec3 out_dir = n * cos(w) + b * sin(w);
	vec3 along = normalize((b * cos(w) - n * sin(w)) * r * turns * TAU + tangent * 0.4);
	vec3 up = cross(along, out_dir);
	float a = UV.y * TAU;
	NORMAL = out_dir * cos(a) + up * sin(a);
	VERTEX = c + out_dir * r + NORMAL * wire;
}

void fragment() {
	ALBEDO = to_screen(to_light(colour));
	ROUGHNESS = 0.38;
	SPECULAR = 0.5;
}
