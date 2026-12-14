// A column of smoke flowing up off the void head: a camera-facing upright
// quad (QuadMesh, 1x1) whose streaky noise scrolls upward and sways more the
// higher it gets, narrowing and thinning to nothing at the top. `drag` bends
// the top back (world metres) so the plume trails as he moves. Dithered, not
// blended. See scripts/characters/void_head.gd.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://shaders/dither.gdshaderinc"

uniform vec3 smoke : source_color = vec3(0.03, 0.0, 0.05);
uniform vec3 edge : source_color = vec3(0.24, 0.07, 0.34);
uniform vec2 size = vec2(0.9, 1.1);     // plume width and height, metres
uniform float base_width = 0.5;         // metres across at the bottom
uniform float flow = 0.5;               // upward speed, m/s
uniform float density = 1.0;
uniform float agitation = 0.0;          // 0..1: shaking
uniform vec3 drag = vec3(0.0);

varying vec2 local;  // metres from the bottom centre

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) { return 0.55 * noise(p) + 0.3 * noise(p * 2.1 + 3.7) + 0.15 * noise(p * 4.3 + 9.1); }

void vertex() {
	local = vec2(VERTEX.x * size.x, (VERTEX.y + 0.5) * size.y);
	float h = local.y / size.y;
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	right = normalize(vec3(right.x, 0.0, right.z));
	vec3 world = MODEL_MATRIX[3].xyz + right * local.x + vec3(0.0, local.y, 0.0) + drag * h * h;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	float h = local.y / size.y;
	float t = TIME;
	float y = local.y;
	// Sway: slow waves travelling up, stronger with height; frantic when shaking.
	float x = local.x + h * (0.07 * sin(y * 5.0 - t * 2.3) + 0.03 * sin(y * 11.0 - t * 3.9 + 1.3));
	x += agitation * 0.06 * sin(t * 31.0 + y * 9.0);
	// Streaks: noise stretched upward and scrolled, so it reads as flowing.
	float n = fbm(vec2(x * 7.0, (y - t * flow) * 2.2));
	float half_w = mix(base_width * 0.5, 0.08, pow(h, 0.7));
	float env = 1.0 - smoothstep(half_w * 0.3, half_w, abs(x));
	env *= smoothstep(0.0, 0.06, h) * (1.0 - smoothstep(0.35, 1.0, h));
	float a = env * smoothstep(0.32, 0.66, n + 0.28 * (1.0 - h) + 0.15 * agitation) * density;
	if (a < bayer4(FRAGCOORD.xy)) discard;
	ALBEDO = mix(edge, smoke, smoothstep(0.25, 0.75, a));
}
