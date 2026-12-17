// The see-through preview of something being placed (EntityPlacer): flat,
// translucent purple, its box edges drawn brighter so its shape reads, a slow
// shimmer, and a red tint where it can't go. It bends round the tiny globe
// like the rest of the world, so it lands exactly where the solid thing will.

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

varying vec3 local_pos;
varying vec3 world_normal;

void vertex() {
	local_pos = (inverse(MODEL_MATRIX) * vec4(VERTEX, 1.0)).xyz;
	float theta;
	vec3 right;
	VERTEX = curve_point(VERTEX, theta, right);
	NORMAL = rotate_about(NORMAL, right, -theta);
	world_normal = NORMAL;
}

void fragment() {
	float edge = 0.0;
	if (box_half.x > 0.0) {
		// On an edge where at least two faces are within `edge_width`.
		vec3 to_face = box_half - abs(local_pos - box_centre);
		vec3 near = step(to_face, vec3(edge_width));
		edge = step(1.5, near.x + near.y + near.z);
	}
	// Faces lit flat: the top brightest, so it keeps the world's facet look.
	float face = 0.78 + 0.22 * clamp(normalize(world_normal).y, 0.0, 1.0);
	float shimmer = 0.88 + 0.12 * sin(TIME * 4.0);
	vec4 body = mix(tint, invalid_tint, invalid);
	vec4 rim = mix(edge_tint, invalid_edge, invalid);
	vec4 c = mix(vec4(body.rgb * face, body.a * shimmer), rim, edge);
	ALBEDO = c.rgb;
	ALPHA = c.a;
}
