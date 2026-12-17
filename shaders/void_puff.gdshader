// A dithered round puff for smoke particles (CPUParticles3D on a QuadMesh):
// faces the camera and fades with the particle's alpha. Black at heart,
// dithering to the fringe colour (purple) as the instance's custom value
// rises (how lit a hair strand is, or how purple a loose puff), more toward
// the puff's rim: each pixel is one colour or the other, never a blend.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
stencil_mode write, compare_always, 1;  // his own outline, not the world's
#include "res://shaders/dither.gdshaderinc"

uniform vec3 core : source_color = vec3(0.03, 0.0, 0.05);
uniform vec3 fringe : source_color = vec3(0.46, 0.2, 0.66);
// How the custom value maps to purple, and how much more of it the rim gets.
uniform vec2 along_purple = vec2(0.05, 0.8);
uniform vec2 rim_purple = vec2(0.3, 0.95);
varying float along;

void vertex() {
	along = INSTANCE_CUSTOM.r;
	mat4 face = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * face * mat4(vec4(s, 0, 0, 0), vec4(0, s, 0, 0), vec4(0, 0, s, 0), vec4(0, 0, 0, 1));
}

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float a = (1.0 - smoothstep(0.3, 1.0, d)) * COLOR.a * 1.6;  // solid core, dithered edge
	if (a < bayer4(FRAGCOORD.xy)) discard;
	float lit = smoothstep(along_purple.x, along_purple.y, along);
	float purple = lit * (0.55 + 0.45 * smoothstep(rim_purple.x, rim_purple.y, d));
	ALBEDO = purple > bayer4(FRAGCOORD.xy + vec2(2.0, 1.0)) ? fringe : core;
}
