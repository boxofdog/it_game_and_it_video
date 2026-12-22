// The void smoke's purple outline: solid against the black, dithering away
// outward. Drawn once all the black is down, and only where there is none
// (void marks the stencil: head and limbs 2, smoke 3), so it runs round the whole
// silhouette and never between two blobs or over his face.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
stencil_mode read, compare_greater, 2;  // where it's under 2

#define INK_RIM
#include "res://shaders/void_ink.gdshaderinc"
#include "res://shaders/dither.gdshaderinc"

uniform vec3 color : source_color = vec3(0.46, 0.2, 0.66);

void fragment() {
	float d = outside(at, reach, seed, TIME);
	if (1.15 - d / rim < bayer4(FRAGCOORD.xy)) discard;
	ALBEDO = color;
	ALPHA = 1.0;
}
