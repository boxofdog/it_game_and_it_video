// A dithered round puff for smoke particles (CPUParticles3D on a QuadMesh):
// faces the camera, uses the particle colour and fades with its alpha.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://shaders/dither.gdshaderinc"

void vertex() {
	mat4 face = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * face * mat4(vec4(s, 0, 0, 0), vec4(0, s, 0, 0), vec4(0, 0, s, 0), vec4(0, 0, 0, 1));
}

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float a = (1.0 - smoothstep(0.3, 1.0, d)) * COLOR.a * 1.6;  // solid core, dithered edge
	if (a < bayer4(FRAGCOORD.xy)) discard;
	ALBEDO = COLOR.rgb;
}
