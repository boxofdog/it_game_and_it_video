// The Imp's void smoke, like ink in water (owner's pick): pitch-black blobs
// that run together into one silhouette. This pass is the black; the purple
// round it is void_puff_rim.gdshader, chained after it by VoidHead.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
stencil_mode write, compare_always, 3;  // void smoke: no rim over it, no world outline, his eyes show through

#include "res://shaders/void_ink.gdshaderinc"

uniform vec3 core : source_color = vec3(0.0);

void fragment() {
	if (outside(at, reach, seed, TIME) > 0.0) discard;
	ALBEDO = core;
}
