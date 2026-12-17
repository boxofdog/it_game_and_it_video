// Toon outline, drawn as a second pass over things that should have one
// (characters and props; not terrain or water). Every face, front and back,
// is grown out across the screen along its normal and pushed back away from
// the camera, so only a rim shows past the silhouette. Drawing both sides
// (not just the back faces of a classic inverted hull) means open or
// double-sided parts, like a coat with no lining or a body cut away under its
// clothes, still get a full rim, whatever their geometry or texture: front
// faces are always tucked behind their own surface, so they never draw over
// it. Bends with the world and fades with it like the main pass.
// Near the model's floor (its lowest point, `floor_offset` below its origin,
// set per object by WorldCurve) the shell is kept just above the ground and
// not pushed back, so the ground can't swallow the outline under the feet.
// Measuring from the lowest point, not the origin, matters: a part whose
// origin sits mid-air (a roof slab) would otherwise have its whole lower half
// treated as floor and its underside dragged up through it.
// It marks the stencil like the hull-outlined surface it belongs to, so the
// screen-space world outline leaves it alone (see screen_outline.gdshader).
// WorldCurve adds it automatically; see scripts/world_curve.gd.

shader_type spatial;
render_mode world_vertex_coords, unshaded, cull_disabled;
stencil_mode write, compare_always, 1;

#include "res://shaders/world_curve.gdshaderinc"

uniform vec4 color : source_color = vec4(0.09, 0.07, 0.07, 1.0);
// Outline width in screen pixels (of the low-res render).
uniform float width_pixels = 1.5;
uniform float push_back = 0.08;
// Below this height above the model's lowest point, the shell hugs the floor.
uniform float floor_band = 0.12;
uniform bool occlusion_fade = false;
// The object's lowest point below its origin, in world metres (negative).
instance uniform float floor_offset = 0.0;
// 1 while the character lies limp (see Ragdoll): floor_offset is then the
// ground under it, and the shell only keeps clear of that ground, so the
// edge along the ground still shows without flattening the body into a slab.
instance uniform float lying = 0.0;
uniform float occlusion_radius = 1.8;

varying vec3 world_pos;

void vertex() {
	float floor_y = MODEL_MATRIX[3].y + floor_offset;
	float near_floor = 1.0 - smoothstep(0.0, floor_band, VERTEX.y - floor_y);
	near_floor *= 1.0 - lying;
	vec3 n = NORMAL;
	// Seen from above, ground distance looks shorter: widen the rim along the
	// ground near the floor so it still reads as about width_pixels.
	// Grow across the screen only: toward or away from the camera adds nothing
	// to the rim, and front faces must not come forward over their surface.
	vec3 across = n - camera_back * dot(n, camera_back);
	vec3 grow = across * width_pixels * pixel_world_size;
	grow.xz *= mix(1.0, 1.0 / max(abs(camera_back.y), 0.35), near_floor);
	vec3 shell = VERTEX + grow;
	shell.y = max(shell.y, mix(shell.y, floor_y + 0.015, near_floor));
	// Lying down: keep the rim just above the ground, and don't push the part
	// along the ground back (that would sink it out of sight).
	float on_ground = lying * (1.0 - smoothstep(0.02, 0.08, shell.y - floor_y));
	shell.y = mix(shell.y, max(shell.y, floor_y + 0.01), lying);
	float theta;
	vec3 right;
	vec3 p = curve_point(shell, theta, right);
	world_pos = curve_point(VERTEX, theta, right);
	// Faces turned toward the camera always go back behind their surface
	// (if that sinks them into the floor, the back faces still draw the rim).
	float facing = smoothstep(-0.15, 0.15, dot(n, camera_back));
	VERTEX = p - camera_back * push_back * max((1.0 - near_floor) * (1.0 - on_ground), facing);
}

void fragment() {
	// No outline in shadows, and none where the object is dithered away.
	if (!is_main_view(CAMERA_POSITION_WORLD) || (occlusion_fade && occluding_player(world_pos, FRAGCOORD.xy, occlusion_radius))) {
		discard;
	}
	ALBEDO = color.rgb;
}
