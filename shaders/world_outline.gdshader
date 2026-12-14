// Toon outline, drawn as a second pass over things that should have one
// (characters and props; not terrain or water). The back faces are pushed out
// along the normals and back away from the camera, so only a rim shows past
// the silhouette. Bends with the world and fades with it like the main pass.
// Near the model's floor (its origin) the shell is kept just above the ground
// and not pushed back, so the ground can't swallow the outline under the feet.
// WorldCurve adds it automatically; see scripts/world_curve.gd.

shader_type spatial;
render_mode world_vertex_coords, unshaded, cull_front;

#include "res://shaders/world_curve.gdshaderinc"

uniform vec4 color : source_color = vec4(0.09, 0.07, 0.07, 1.0);
// Outline width in screen pixels (of the low-res render).
uniform float width_pixels = 1.5;
uniform float push_back = 0.08;
// Below this height above the model's origin, the shell hugs the floor.
uniform float floor_band = 0.12;
uniform bool occlusion_fade = false;
uniform float occlusion_radius = 1.8;

varying vec3 world_pos;

void vertex() {
	float floor_y = MODEL_MATRIX[3].y;
	float near_floor = 1.0 - smoothstep(0.0, floor_band, VERTEX.y - floor_y);
	vec3 n = NORMAL;
	// Seen from above, ground distance looks shorter: widen the rim along the
	// ground near the floor so it still reads as about width_pixels.
	vec3 grow = n * width_pixels * pixel_world_size;
	grow.xz *= mix(1.0, 1.0 / max(abs(camera_back.y), 0.35), near_floor);
	vec3 shell = VERTEX + grow;
	shell.y = max(shell.y, mix(shell.y, floor_y + 0.015, near_floor));
	float theta;
	vec3 right;
	vec3 p = curve_point(shell, theta, right);
	world_pos = curve_point(VERTEX, theta, right);
	VERTEX = p - camera_back * push_back * (1.0 - near_floor);
}

void fragment() {
	// No outline in shadows, and none where the object is dithered away.
	if (!is_main_view(CAMERA_POSITION_WORLD) || (occlusion_fade && occluding_player(world_pos, FRAGCOORD.xy, occlusion_radius))) {
		discard;
	}
	ALBEDO = color.rgb;
}
