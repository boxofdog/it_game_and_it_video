// The Imp's own black soaked through what he wears, from his neck down to
// `level` (world height), its edge dithered: laid over his clothes while he's
// melting into void or taking shape out of it (scripts/characters/void_buds.gd).
shader_type spatial;
render_mode world_vertex_coords, unshaded;
stencil_mode write, compare_always, 2;  // void, as his own body

#include "res://shaders/world_curve.gdshaderinc"

uniform vec3 core : source_color = vec3(0.0);
uniform float level = 0.0;

varying float high;

void vertex() {
	high = VERTEX.y;
	float theta;
	vec3 right;
	VERTEX = curve_point(VERTEX, theta, right) + camera_back * 0.004;
}

void fragment() {
	if (high < level + (bayer4(FRAGCOORD.xy) - 0.5) * 0.1) discard;
	ALBEDO = core;
}
