// The smoke puffs' share of the world-outline prohibition (see
// outline_mask.gdshader): each puff's whole round disc, dithered gaps
// included, pulled a little toward the camera, marks the stencil and draws
// nothing. Chained after void_puff.gdshader by VoidHead.

shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
stencil_mode write, compare_always, 1;

uniform float pull_forward = 0.35;

void vertex() {
	mat4 face = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * face * mat4(vec4(s, 0, 0, 0), vec4(0, s, 0, 0), vec4(0, 0, s, 0), vec4(0, 0, 0, 1));
	VERTEX.z += pull_forward / max(s, 0.001);  // toward the camera
}

void fragment() {
	if (length(UV - 0.5) > 0.55 || COLOR.a < 0.02) discard;
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
