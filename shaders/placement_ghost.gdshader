// The see-through preview of something being placed (EntityPlacer): flat,
// translucent purple, its box edges drawn brighter so its shape reads, a slow
// shimmer, and a red tint where it can't go. For sunken structures (a pond,
// `ground_rim > 0.5`), vertices slide toward the camera so it reads through
// the ground with bright ground/floor rims. Bends round the tiny globe like
// the rest of the world, so it lands exactly where the solid thing will.

shader_type spatial;
render_mode world_vertex_coords, unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

#include "res://shaders/world_curve.gdshaderinc"

uniform vec4 tint : source_color = vec4(0.58, 0.16, 1.0, 0.55);
uniform vec4 edge_tint : source_color = vec4(0.84, 0.55, 1.0, 1.0);
uniform vec4 invalid_tint : source_color = vec4(0.92, 0.26, 0.36, 0.4);
uniform vec4 invalid_edge : source_color = vec4(1.0, 0.6, 0.62, 0.9);
// 0 where it can go, 1 where it can't.
uniform float invalid : hint_range(0.0, 1.0) = 0.0;
// The box the edges are drawn round, in the ghost's own space (half size 0 = no edges).
uniform vec3 box_centre = vec3(0.0);
uniform vec3 box_half = vec3(0.0);
uniform float edge_width = 0.035;
// For things sunk into the ground: a bright line where they meet it (local
// height 0) and round their floor (`rim_floor`, local height; 0 = none).
uniform float ground_rim = 0.0;
uniform float rim_floor = 0.0;
uniform float rim_width = 0.1;
// Sunk things read fainter through the ground; this much more opaque.
uniform float inset_boost = 1.35;

varying vec3 local_pos;
varying vec3 world_normal;

void vertex() {
	local_pos = (inverse(MODEL_MATRIX) * vec4(VERTEX, 1.0)).xyz;
	float theta;
	vec3 right;
	VERTEX = curve_point(VERTEX, theta, right);
	NORMAL = rotate_about(NORMAL, right, -theta);
	world_normal = NORMAL;
	if (ground_rim > 0.5) {
		// Sunk below the ground: slide toward the camera along the view
		// (which doesn't move it on screen, the view being orthographic)
		// until it's level with the ground along its line of sight, so the
		// ground over it doesn't hide it but anything standing in front does.
		float below = max(-local_pos.y, 0.0);
		VERTEX += camera_back * (below / max(camera_back.y, 0.2) + 0.04);
	}
}

void fragment() {
	float edge = 0.0;
	if (box_half.x > 0.0) {
		// On an edge where at least two faces are within `edge_width`.
		vec3 to_face = box_half - abs(local_pos - box_centre);
		vec3 near = step(to_face, vec3(edge_width));
		edge = step(1.5, near.x + near.y + near.z);
	}
	if (ground_rim > 0.5) {
		float w = rim_width;
		edge = max(edge, step(abs(local_pos.y), w));
		if (rim_floor < 0.0) {
			edge = max(edge, step(abs(local_pos.y - rim_floor), w) * step(0.5, 1.0 - abs(world_normal.y)));
		}
	}
	// Faces lit flat: the top brightest, so it keeps the world's facet look.
	float face = 0.78 + 0.22 * clamp(normalize(world_normal).y, 0.0, 1.0);
	float shimmer = 0.88 + 0.12 * sin(TIME * 4.0);
	vec4 body = mix(tint, invalid_tint, invalid);
	vec4 rim = mix(edge_tint, invalid_edge, invalid);
	if (ground_rim > 0.5 && rim_floor < 0.0) {
		face *= mix(1.0, 0.68, clamp(local_pos.y / rim_floor, 0.0, 1.0));  // deeper is darker
		body.a = min(body.a * inset_boost, 0.9);
	}
	vec4 c = mix(vec4(body.rgb * face, body.a * shimmer), rim, edge);
	ALBEDO = c.rgb;
	ALPHA = c.a;
}
