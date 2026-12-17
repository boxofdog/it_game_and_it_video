// A dithered round puff for smoke particles (CPUParticles3D on a QuadMesh):
// faces the camera and fades with the particle's alpha. Black at heart,
// dithering to the fringe colour (purple) as the instance's custom value
// rises (how lit a hair strand is, or how purple a loose puff), more toward
// the puff's rim: each pixel is one colour or the other, never a blend.
// Loose puffs (custom b = 1, custom g = age 0..1) are a poof (owner's brief):
// each comes out as a single pixel, slowly swells, then hollows out into a
// ring that keeps expanding as it dissolves. Hair wisps (b = 0) are left as is.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
stencil_mode write, compare_always, 1;  // his own outline, not the world's
#include "res://shaders/dither.gdshaderinc"

uniform vec3 core : source_color = vec3(0.03, 0.0, 0.05);
uniform vec3 fringe : source_color = vec3(0.46, 0.2, 0.66);
// How the custom value maps to purple, and how much more of it the rim gets.
uniform vec2 along_purple = vec2(0.05, 0.8);
uniform vec2 rim_purple = vec2(0.3, 0.95);
// The quad's size before scaling (VoidHead's puff quad), to start a poof at a pixel.
uniform float quad_size = 0.22;
// Poof timing (fractions of its life): swelling to full size by grow_until;
// hollowing from hollow_from; an extra swell as it goes; dissolved by the end.
uniform float grow_until = 0.55;
uniform float hollow_from = 0.4;
uniform float last_swell = 0.35;
global uniform float pixel_world_size;
varying float along;
varying float age;
varying float poof;

void vertex() {
	along = INSTANCE_CUSTOM.r;
	age = INSTANCE_CUSTOM.g;
	poof = INSTANCE_CUSTOM.b;
	mat4 face = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	float s = length(MODEL_MATRIX[0].xyz);
	if (poof > 0.5) {
		// From one pixel, easing up to full size (slowly, settling in), then a
		// last swell as it hollows away.
		float g = smoothstep(0.0, grow_until, age);
		g = 1.0 - (1.0 - g) * (1.0 - g);
		float full = s * (1.0 + last_swell * smoothstep(hollow_from, 1.0, age));
		s = mix(1.2 * pixel_world_size / quad_size, full, g);
	}
	MODELVIEW_MATRIX = VIEW_MATRIX * face * mat4(vec4(s, 0, 0, 0), vec4(0, s, 0, 0), vec4(0, 0, s, 0), vec4(0, 0, 0, 1));
}

void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float a = (1.0 - smoothstep(0.3, 1.0, d)) * COLOR.a * 1.6;  // solid core, dithered edge
	if (poof > 0.5) {
		// Solid while it swells; then a hole opens in the middle and widens out
		// to the rim, dithered, so it thins to a ring and dissolves.
		float k = smoothstep(hollow_from, 1.0, age);
		float hole = k * 1.05;
		a = (1.0 - smoothstep(0.55, 1.0, d)) * smoothstep(hole - 0.35, hole, d) * (1.0 - smoothstep(0.75, 1.0, age)) * 1.6;
	}
	if (a < bayer4(FRAGCOORD.xy)) discard;
	float lit = smoothstep(along_purple.x, along_purple.y, along);
	float purple = lit * (0.55 + 0.45 * smoothstep(rim_purple.x, rim_purple.y, d));
	ALBEDO = purple > bayer4(FRAGCOORD.xy + vec2(2.0, 1.0)) ? fringe : core;
}
