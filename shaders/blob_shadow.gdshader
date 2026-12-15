// A character's contact shadow, projected straight down onto whatever is
// under him: a round column of shade (radius, from a little above his feet to
// `drop` below) darkens every surface already drawn inside it, so it drapes
// over stair edges, risers, slopes and the water like a real shadow. Solid
// core, dithered pixel rim, multiplied in as shade is. Drawn on the inside of a
// box round that column; each pixel's surface comes from the depth buffer.
// See scripts/characters/blob_shadow.gd.
shader_type spatial;
render_mode world_vertex_coords, unshaded, blend_mul, depth_draw_never, depth_test_disabled, cull_front, shadows_disabled, fog_disabled;

#include "res://shaders/world_curve.gdshaderinc"

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform vec3 tint : source_color = vec3(0.8, 0.74, 0.71);  // warm, as the sun's shade, a little deeper
// Where the solid core gives way to the dithered rim (0..1 of the radius).
uniform float core = 0.6;
// 0..1: how much of the shadow shows (fades as he leaves the ground).
uniform float strength = 1.0;
// The column: centred on the ground under him (world, before the globe bends it).
uniform vec3 centre;
uniform float radius = 0.32;
uniform float rise = 0.06;  // shades this far above the ground under him
uniform float drop = 0.9;   // ...and this far below it, fading out towards the bottom

void vertex() {
	float theta;
	vec3 right;
	VERTEX = curve_point(VERTEX, theta, right);
}

void fragment() {
	float depth = texture(depth_texture, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
#endif
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view.xyz /= view.w;
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xyz;
	float theta;
	vec3 right;
	vec3 rel = world - curve_point(centre, theta, right);
	float r = length(rel.xz) / radius;
	float cover = (1.0 - smoothstep(core, 1.0, r)) * strength;
	cover *= 1.0 - smoothstep(drop * 0.5, drop, -rel.y);
	if (r > 1.0 || rel.y > rise || rel.y < -drop || cover < bayer4(FRAGCOORD.xy)) {
		discard;
	}
	ALBEDO = tint;
}
