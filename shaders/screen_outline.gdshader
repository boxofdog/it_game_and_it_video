// The world's outline, drawn over the finished picture (a full-screen quad on
// the IsoCamera) instead of per object, so it follows the geometry as you see
// it: a house built from several pieces gets one line along its real
// silhouette and its creases, never a rim per piece.
//
// Depth only, no normals: the camera is orthographic, so on any flat surface
// depth changes evenly across the screen. A pixel whose depth isn't the average
// of its neighbours sits on an edge. Nearer than its neighbours (convex): the
// near side of a silhouette, or a ridge. Farther (concave): a valley, like
// where a wall meets the ground, unless it's the far side of a silhouette,
// which is left alone so the line sits just inside whatever is in front.
// Both tests allow for how steeply the surface already slopes away, so the
// ground curving off over the globe doesn't fill with lines.
//
// Characters are off limits: they keep their own hull outline (purple for his
// void bits), and they and an invisible shell a few pixels round them (the
// outline masks, drawn just before this at priority -128) mark the stencil,
// which this pass skips, so they never get a second, heavier line. It also skips what's dithered away round
// the player, so fading trees don't speckle with lines.

shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
stencil_mode read, compare_greater, 1;  // only where it's unmarked (void marks it 2 or 3)

#include "res://shaders/world_curve.gdshaderinc"

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec4 color : source_color = vec4(0.09, 0.07, 0.07, 1.0);
// A step in depth this many low-res pixels deep is a silhouette's far side.
uniform float jump_pixels = 4.0;
// A bend this sharp (change in depth slope, in pixel widths) is an edge...
uniform float crease = 0.8;
// ...plus this much of the local depth slope (more = fewer lines on surfaces
// seen at a glancing angle, and on gently faceted things like tree cones).
uniform float slope_tolerance = 0.7;
// Lines fade into the fog like everything else (set from the Environment).
uniform float fog_begin = 44.0;
uniform float fog_end = 68.0;
uniform float occlusion_radius = 1.8;

void vertex() {
	POSITION = vec4(VERTEX.xy, 0.5, 1.0);
}

// Distance from the camera plane (metres) at a screen position.
float depth_at(vec2 uv, mat4 inv_projection) {
	return -view_pos_from_depth(uv, texture(depth_tex, uv).r, inv_projection).z;
}

void fragment() {
	vec2 px = 1.0 / VIEWPORT_SIZE;
	float c = depth_at(SCREEN_UV, INV_PROJECTION_MATRIX);
	float l = depth_at(SCREEN_UV - vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float r = depth_at(SCREEN_UV + vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float u = depth_at(SCREEN_UV - vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	float d = depth_at(SCREEN_UV + vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	float sx = l + r - 2.0 * c;
	float sy = u + d - 2.0 * c;
	float slope = max(abs(r - l), abs(d - u)) * 0.5;
	float t = crease * pixel_world_size + slope_tolerance * slope;
	bool convex = max(sx, sy) > t;
	// The surface's own slope, from the gentler side of each axis, so a drop
	// beside the pixel can't count as slope and excuse itself: otherwise the
	// background just outside a silhouette (a character's own outline) got a
	// second line.
	float own_slope = max(min(abs(r - c), abs(c - l)), min(abs(d - c), abs(c - u)));
	bool far_side = c - min(min(l, r), min(u, d)) > jump_pixels * pixel_world_size + 2.0 * own_slope;
	bool concave = min(sx, sy) < -t && !far_side;
	if (!(convex || concave)) {
		discard;
	}
	// Leave alone what's being dithered away between the camera and the player.
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 0.0, 1.0);
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xy / view.w, -c, 1.0)).xyz;
	if (player_occlusion_fade(world, occlusion_radius) > 0.0) {
		discard;
	}
	// Keep contour ink on drops. Quieten the many small ridges on conifers.
	float drop = max(max(sx, sy), 0.0);
	float ink = mix(0.18, 0.85, smoothstep(0.4, 1.1, drop));
	// Forest crowns have a ridge every few pixels at this scale.
	ink *= 1.0 - 0.87 * smoothstep(4.0, 6.0, world.y - map_view.y);
	ALBEDO = mix(color.rgb, vec3(0.023, 0.064, 0.056), map_view.x);
	ALPHA = color.a * mix(1.0 - smoothstep(fog_begin, fog_end, c), ink, map_view.x);
}
