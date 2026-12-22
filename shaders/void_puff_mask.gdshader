// The void smoke's share of the world-outline prohibition (see
// outline_mask.gdshader): each blob out to the edge of its rim, dithered gaps
// included and no further, marks the stencil and draws nothing. Chained last
// by VoidHead.

shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
stencil_mode read, write, compare_greater, 1;  // where unmarked: void keeps its own

#define INK_RIM
#include "res://shaders/void_ink.gdshaderinc"

void fragment() {
	if (outside(at, reach, seed, TIME) > rim) discard;
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
