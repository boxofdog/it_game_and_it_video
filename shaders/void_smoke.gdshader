// Smoke hair on the void head: camera-facing ribbons built each frame by
// scripts/characters/void_head.gd (UV.x root to tip, UV.y across, COLOR.r a
// per-strand seed). Streaky noise flows out along each strand, edges and tips
// thin away, with a purple sheen at the edges; dithered, not blended.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://shaders/dither.gdshaderinc"

uniform vec3 smoke : source_color = vec3(0.03, 0.0, 0.05);
uniform vec3 edge : source_color = vec3(0.24, 0.07, 0.34);
uniform float flow = 1.1;       // strand lengths per second
uniform float density = 1.0;
uniform float agitation = 0.0;  // 0..1: shaking

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { return 0.55 * noise(p) + 0.3 * noise(p * 2.1 + 3.7) + 0.15 * noise(p * 4.3 + 9.1); }

void fragment() {
	float along = UV.x;
	float seed = COLOR.r * 17.0;
	float across = abs(UV.y * 2.0 - 1.0);
	float n = fbm(vec2(along * 4.0 - TIME * flow * (1.0 + agitation) + seed, UV.y * 2.5 + seed));
	float body = 1.0 - smoothstep(0.3, 1.0, across + 0.25 * (n - 0.5));
	float a = body * smoothstep(0.2, 0.55, n + 0.45 * (1.0 - along)) * (1.0 - smoothstep(0.7, 1.0, along));
	a *= density * (1.0 + 0.4 * agitation);
	if (a < bayer4(FRAGCOORD.xy)) discard;
	// Dark core with a purple sheen along each strand's edges, so the hair
	// still reads where it crosses the black head.
	vec3 col = mix(edge, smoke, smoothstep(0.3, 0.8, a));
	ALBEDO = mix(col, edge, smoothstep(0.5, 0.85, across) * 0.85);
}
