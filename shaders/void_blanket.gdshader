// The Imp's blanket of void: pitch black, its folds and edges picked out in
// dithered purple as his own are (see void_blanket.gdshaderinc).
shader_type spatial;
render_mode world_vertex_coords, unshaded, cull_disabled;
stencil_mode write, compare_always, 3;  // void: no world outline

#include "res://shaders/void_blanket.gdshaderinc"

uniform vec3 core : source_color = vec3(0.0);
uniform vec3 edge : source_color = vec3(0.46, 0.2, 0.66);

void vertex() {
	vec3 n;
	vec3 outward;
	vec3 p = sheet_facing(UV, n, outward);
	float theta;
	vec3 right;
	VERTEX = curve_point(p, theta, right);
	if (is_main_view(CAMERA_POSITION_WORLD)) {
		VERTEX += camera_back * forward;  // (its shadow stays under it)
	}
	NORMAL = n;
}

void fragment() {
	float grazing = 1.0 - abs(dot(normalize(NORMAL), VIEW));
	ALBEDO = smoothstep(0.62, 1.05, grazing) > bayer4(FRAGCOORD.xy) ? edge : core;
}
