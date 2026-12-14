// Toon outline, drawn as a second pass over things that should have one
// (characters and props; not terrain or water). The back faces are pushed out
// along the normals and back away from the camera, so only a rim shows past
// the silhouette. Bends with the world and fades with it like the main pass.
// WorldCurve adds it automatically; see scripts/world_curve.gd.

shader_type spatial;
render_mode world_vertex_coords, unshaded, cull_front;

#include "res://shaders/world_curve.gdshaderinc"

uniform vec4 color : source_color = vec4(0.09, 0.07, 0.07, 1.0);
// Outline width in screen pixels (of the low-res render).
uniform float width_pixels = 1.5;
uniform float push_back = 0.08;
uniform bool occlusion_fade = false;
uniform float occlusion_radius = 1.8;

varying vec3 world_pos;

void vertex() {
	float theta;
	vec3 right;
	vec3 p = curve_point(VERTEX, theta, right);
	vec3 n = rotate_about(NORMAL, right, -theta);
	world_pos = p;
	VERTEX = p + n * width_pixels * pixel_world_size - camera_back * push_back;
}

void fragment() {
	// No outline in shadows, and none where the object is dithered away.
	if (!is_main_view(CAMERA_POSITION_WORLD) || (occlusion_fade && occluding_player(world_pos, FRAGCOORD.xy, occlusion_radius))) {
		discard;
	}
	ALBEDO = color.rgb;
}
