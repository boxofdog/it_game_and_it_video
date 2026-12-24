// The purple outline of the Imp's blanket of void, `grow` screen pixels out
// from it and as thick with dither as `solid`: VoidBlanket chains a few, each
// further out and thinner, as his smoke's rim fades (see void_puff_rim.gdshader).
shader_type spatial;
render_mode world_vertex_coords, unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
stencil_mode read, compare_greater, 2;  // never over void

#include "res://shaders/void_blanket.gdshaderinc"

uniform vec3 color : source_color = vec3(0.46, 0.2, 0.66);
uniform float grow = 1.0;
uniform float solid = 1.0;

void vertex() {
	vec3 n;
	vec3 p = sheet_facing(UV, n);
	// A pool's edge faces out along what it's on, so its outline goes all round.
	n = mix(n, lie(vec3(cos(UV.x * 2.0 * PI), 0.0, sin(UV.x * 2.0 * PI))), pooled * (1.0 - swung(UV.y)) * step(0.8, UV.y));
	vec3 across = n - camera_back * dot(n, camera_back);
	float theta;
	vec3 right;
	VERTEX = curve_point(p, theta, right) + across / max(length(across), 0.05) * grow * pixel_world_size;
	VERTEX += camera_back * (0.03 + forward);
}

void fragment() {
	if (solid < bayer4(FRAGCOORD.xy)) discard;
	ALBEDO = color;
	ALPHA = 1.0;
}
