// Shared by the world shaders: the "tiny globe" bend and the dithered fade of
// things standing between the camera and the player. See world_curved.gdshader.

global uniform vec4 map_view; // style weight, grid origin Y, metres per terrace, treads per flight
global uniform vec3 curve_origin;
global uniform vec3 curve_forward;
global uniform float curve_radius; // 0 or less = flat world
global uniform vec3 player_position; // set by IsoCamera, for occlusion fading
global uniform vec3 camera_back;     // unit vector pointing from the world toward the camera
global uniform vec3 main_camera_position; // so we can tell the real view apart from shadow passes
global uniform float pixel_world_size; // metres per low-res pixel, set by IsoCamera

#include "res://shaders/dither.gdshaderinc"

// Reconstruct view-space position from screen UV and raw depth texture value.
vec3 view_pos_from_depth(vec2 uv, float raw_depth, mat4 inv_projection) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(uv, raw_depth) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(uv * 2.0 - 1.0, raw_depth);
#endif
	vec4 view = inv_projection * vec4(ndc, 1.0);
	return view.xyz / view.w;
}

vec3 rotate_about(vec3 v, vec3 axis, float a) {
	// Rodrigues' rotation formula
	return v * cos(a) + cross(axis, v) * sin(a) + axis * dot(axis, v) * (1.0 - cos(a));
}

// Bend a world-space point round the globe; `theta` is how far round it went
// (rotate normals by -theta about `right` to match).
vec3 curve_point(vec3 p, out float theta, out vec3 right) {
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 fwd = normalize(vec3(curve_forward.x, 0.0, curve_forward.z));
	right = normalize(cross(fwd, up));
	theta = 0.0;
	if (curve_radius <= 0.0) {
		return p;
	}
	vec3 rel = p - curve_origin;
	float s = dot(rel, fwd);          // distance "up the screen" along the ground
	float h = rel.y;                  // height above the curve origin
	vec3 lateral = rel - fwd * s - up * h;
	theta = s / curve_radius;         // how far round the globe we are
	float r = curve_radius + h;
	vec3 radial = fwd * sin(theta) + up * cos(theta);
	// A flat tile can straddle the crest without any vertex touching it.
	// Raise vertices within half a 1 m tile diagonal to the exact silhouette,
	// tapering back to the circle over the next half diagonal. Keep depth.
	vec3 screen_up = cross(camera_back, right);
	float gap = max(0.0, 1.0 - dot(radial, screen_up));
	float distance_sq = 2.0 * curve_radius * curve_radius * gap;
	float lift = r * gap * (1.0 - smoothstep(0.5, 2.0, distance_sq));
	return curve_origin + lateral + radial * r - up * curve_radius + screen_up * lift;
}

bool is_main_view(vec3 camera_position_world) {
	return distance(camera_position_world, main_camera_position) < 0.05;
}

// 0..1 fade weight for surfaces between the camera and the player.
float player_occlusion_fade(vec3 world_pos, float radius) {
	vec3 rel = world_pos - (player_position + vec3(0.0, 0.6, 0.0));
	float toward = dot(rel, camera_back);                // how far in front of the player
	float sideways = length(rel - camera_back * toward); // distance from the player's line of sight
	return smoothstep(radius, radius * 0.6, sideways) * smoothstep(0.2, 1.2, toward);
}

// True where something between the camera and the player should be dithered away.
bool occluding_player(vec3 world_pos, vec2 frag, float radius) {
	return player_occlusion_fade(world_pos, radius) > bayer4(frag);
}
