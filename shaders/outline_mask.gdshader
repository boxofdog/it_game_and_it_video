// Keeps the screen-space world outline off characters: an invisible shell a
// few pixels bigger than the body, pulled a little toward the camera so the
// ground right behind and under the character can't hide it, that only marks
// the stencil (see screen_outline.gdshader, which skips marked pixels). The
// character's own hull outline sits inside it, so the world never draws a
// second line round them, under their feet or in the gaps of their outline.
// It draws in the see-through queue at the lowest priority, just before the
// world outline. WorldCurve chains it after each hull outline pass.

shader_type spatial;
render_mode world_vertex_coords, unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
stencil_mode read, write, compare_greater, 1;  // where unmarked: void keeps its own

#include "res://shaders/world_curve.gdshaderinc"

// How far past the body the prohibition reaches, in low-res screen pixels.
uniform float grow_pixels = 4.0;
uniform float pull_forward = 0.35;
uniform float floor_band = 0.12;
instance uniform float floor_offset = 0.0;

void vertex() {
	float floor_y = MODEL_MATRIX[3].y + floor_offset;
	float near_floor = 1.0 - smoothstep(0.0, floor_band, VERTEX.y - floor_y);
	vec3 grow = NORMAL * grow_pixels * pixel_world_size;
	grow.xz *= mix(1.0, 1.0 / max(abs(camera_back.y), 0.35), near_floor);
	vec3 shell = VERTEX + grow;
	float theta;
	vec3 right;
	vec3 p = curve_point(shell, theta, right);
	VERTEX = p + camera_back * pull_forward;
}

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
