// The Imp's void smoke, like ink in water (owner's pick): pitch-black blobs
// that run together into one silhouette. This pass is the black; the purple
// round it is void_puff_rim.gdshader, chained after it by VoidHead.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
stencil_mode write, compare_always, 3;  // void smoke: no rim over it, no world outline, his eyes show through

#include "res://shaders/void_ink.gdshaderinc"

// Smoke behind his head is drawn on it instead, so it covers the glow and the
// outline round the ball there: no hairline, his skin just turns to smoke
// (owner's brief). Whatever is in front of his head still hides it.
uniform vec3 core : source_color = vec3(0.0);
uniform vec4 head = vec4(0.0);  // his head ball: its middle (world) and radius (VoidHead)
uniform float past_edge = 2.5;  // how far past the ball its outline reaches, in screen pixels

void fragment() {
	if (outside(at, reach, seed, TIME) > 0.0) discard;
	ALBEDO = core;
	vec3 middle = (VIEW_MATRIX * vec4(head.xyz, 1.0)).xyz;
	float radius = head.w + past_edge * pixel_world_size;
	float in_front = radius * radius - dot(VERTEX.xy - middle.xy, VERTEX.xy - middle.xy);
	vec3 p = VERTEX;
	if (in_front > 0.0) p.z = max(p.z, middle.z + sqrt(in_front));
	vec4 clip = PROJECTION_MATRIX * vec4(p, 1.0);
	DEPTH = clip.z / clip.w;
}
