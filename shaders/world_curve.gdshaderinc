// Shared by the world shaders: the "tiny globe" bend and the dithered fade of
// things standing between the camera and the player. See world_curved.gdshader.

global uniform vec3 curve_origin;
global uniform vec3 curve_forward;
global uniform float curve_radius; // 0 or less = flat world
global uniform vec3 player_position; // set by IsoCamera, for occlusion fading
global uniform vec3 camera_back;     // unit vector pointing from the world toward the camera
global uniform vec3 main_camera_position; // so we can tell the real view apart from shadow passes
global uniform float pixel_world_size; // metres per low-res pixel, set by IsoCamera

// 4x4 ordered dither: gives a crisp pixel-art "screen door" fade
float bayer4(vec2 frag) {
	const float m[16] = {0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0};
	ivec2 p = ivec2(mod(frag, 4.0));
	return (m[p.x + p.y * 4] + 0.5) / 16.0;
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

// True where something between the camera and the player should be dithered away.
bool occluding_player(vec3 world_pos, vec2 frag, float radius) {
	vec3 rel = world_pos - (player_position + vec3(0.0, 0.6, 0.0));
	float toward = dot(rel, camera_back);          // how far in front of the player
	float sideways = length(rel - camera_back * toward); // distance from the player's line of sight
	float fade = smoothstep(radius, radius * 0.6, sideways) * smoothstep(0.2, 1.2, toward);
	return fade > bayer4(frag);
}
