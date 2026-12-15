// A character's contact shadow: a round patch of shade right under him,
// darkening the ground beneath it (multiplied in, as shade does), with a solid
// core and a dithered pixel rim. Bent round the tiny globe like the ground it
// lies on. See scripts/characters/blob_shadow.gd.
shader_type spatial;
render_mode world_vertex_coords, unshaded, blend_mul, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://shaders/world_curve.gdshaderinc"

uniform vec3 tint : source_color = vec3(0.8, 0.74, 0.71);  // warm, as the sun's shade, a little deeper
// Where the solid core gives way to the dithered rim (0..1 of the radius).
uniform float core = 0.6;
// 0..1: how much of the shadow shows (fades as he leaves the ground).
uniform float strength = 1.0;

void vertex() {
	float theta;
	vec3 right;
	VERTEX = curve_point(VERTEX, theta, right);
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float cover = (1.0 - smoothstep(core, 1.0, r)) * strength;
	if (r > 1.0 || cover < bayer4(FRAGCOORD.xy)) {
		discard;
	}
	ALBEDO = tint;
}
