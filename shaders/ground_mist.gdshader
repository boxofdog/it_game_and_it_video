// Low ground mist (see scripts/lighting/ground_mist.gd): a stack of thin
// shells draped over the ground mesh, each a drifting noise cut into game
// pixels by an ordered dither, so it reads as pixel-art vapour with depth.
// Where a character walks it parts: a trail map (red channel, 1 = just
// walked through) thins it and pushes it aside, and it drifts back in as the
// trail fades.
shader_type spatial;
render_mode world_vertex_coords, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

#include "res://shaders/world_curve.gdshaderinc"

uniform sampler2D noise_tex : repeat_enable, filter_linear;
uniform sampler2D trail_tex : repeat_disable, filter_linear;
// The world XZ rectangle the trail map covers: origin x, z, then size.
uniform vec4 trail_rect = vec4(-32.0, -32.0, 64.0, 64.0);
uniform vec3 color : source_color = vec3(0.97, 0.94, 0.96);
uniform float opacity : hint_range(0.0, 1.0) = 0.55;
// 0 none .. 1 everywhere.
uniform float amount : hint_range(0.0, 1.0) = 0.45;
// Top of the mist above the ground (metres).
uniform float height = 0.35;
// Noise features per metre, and how fast it drifts (metres a second).
uniform float scale = 0.12;
uniform vec2 drift = vec2(0.14, 0.05);
// How far (metres) the mist is shoved aside along a fresh trail's edge, and
// how much it banks up there.
uniform float push = 0.8;
uniform float pile = 0.5;
// 0 for the bottom shell .. 1 for the top one.
instance uniform float layer = 0.0;

varying vec3 flat_pos;
varying float up;

void vertex() {
	up = NORMAL.y;
	vec3 p = VERTEX + vec3(0.0, 0.02 + layer * height, 0.0);
	flat_pos = p;
	float theta;
	vec3 right;
	VERTEX = curve_point(p, theta, right);
}

float trail_at(vec2 xz) {
	vec2 uv = (xz - trail_rect.xy) / trail_rect.zw;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		return 0.0;
	}
	return clamp(texture(trail_tex, uv).r, 0.0, 1.0);
}

void fragment() {
	if (up < 0.6) {
		discard;  // not on cliff faces
	}
	vec2 xz = flat_pos.xz;
	float t = trail_at(xz);
	float e = 0.3;
	vec2 grad = vec2(trail_at(xz + vec2(e, 0.0)) - trail_at(xz - vec2(e, 0.0)),
			trail_at(xz + vec2(0.0, e)) - trail_at(xz - vec2(0.0, e)));
	// Seen here is the mist that was nearer the path: shoved outward.
	vec2 q = xz + grad * push + vec2(layer * 0.7, -layer * 0.4);
	vec2 uv = (q + TIME * drift) * scale;
	float n = texture(noise_tex, uv).r * 0.65 + texture(noise_tex, uv * 2.3 - TIME * drift * scale * 1.7).r * 0.35;
	float edge = 1.0 - amount;
	float density = smoothstep(edge, edge + 0.12, n);
	density *= 1.0 - layer * 0.6;  // thinner toward the top
	density *= (1.0 - t) + pile * 4.0 * t * (1.0 - t);
	if (density < bayer4(FRAGCOORD.xy)) {
		discard;
	}
	ALBEDO = color;
	ALPHA = opacity;
}
