// Thin translucent shells draped over the ground by GroundMist.
// A fresh trail (red = 1) thins and displaces the mist around the pegs.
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
// Sideways displacement at the edge of a fresh trail (metres).
uniform float push = 0.08;
uniform float shell_fraction;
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
	// Slow banks bend longer wisps, with finer detail drifting through them.
	vec2 wind = TIME * drift * scale;
	vec2 uv = q * scale;
	float detail = mix(texture(noise_tex, uv + wind).r,
			texture(noise_tex, uv * 2.3 + wind * 0.6).r, 0.35);
	float wide = texture(noise_tex, uv * vec2(0.33, 0.55) + wind * 0.16).r;
	vec2 along = vec2(uv.x * 0.64 - uv.y * 0.75, uv.x * 0.75 + uv.y * 0.64);
	vec2 bend = vec2(wide * 0.24 - wind.x * 0.54, detail * 0.05);
	float wisp = texture(noise_tex, along * vec2(0.36, 1.45) + bend).r;
	float edge = 0.65 - amount * (2.0 / 3.0);
	float bank = smoothstep(edge, edge + 0.3, detail * 0.18 + wide * 0.26 + wisp * 0.56);

	// Keep a faint veil at the ground. Only the thicker banks reach full height.
	float density = mix(0.09, 1.0, bank) * smoothstep(0.0, 0.35, amount);
	density *= 1.0 - smoothstep(0.0, 0.6 + 0.43 * bank, layer);
	density *= 1.0 - 0.14 * t;
	// Share optical depth across shells. Dither only the last alpha step.
	float alpha = 1.0 - exp(-2.52 * opacity * density * shell_fraction);
	ALBEDO = color;
	ALPHA = floor((1.0 - map_view.x) * alpha * 64.0 + bayer4(FRAGCOORD.xy)) / 64.0;
}
