// The Imp as a blanket of void (see scripts/characters/void_blanket.gd): one
// sheet, a disc moved between two shapes: spread out (a square blanket in the
// air, or a ragged pool on the ground or a door) and wrapped right round something (a
// large item, or his own trunk, as a lump). Shared by the black itself
// (void_blanket.gdshader) and its purple outline (void_blanket_rim.gdshader),
// so they always agree. UV: x round the disc, y middle (0) to rim (1).

#include "res://shaders/world_curve.gdshaderinc"
#include "res://shaders/dither.gdshaderinc"

uniform vec3 over = vec3(0.0);  // the middle of the spread sheet
uniform vec2 way = vec2(0.0, 1.0);  // from him to the item, along the ground
uniform float reared = 0.0;  // the sheet's far edge tipped up (radians)
uniform float reach = 1.0;  // half the sheet's width
uniform vec3 item_at = vec3(0.0);  // the item's middle
uniform vec3 item_half = vec3(0.4);  // half its size
uniform float ground = 0.0;
uniform float wrapped = 0.0;  // 0 spread out .. 1 wrapped round the item
uniform float trail = 0.5;  // how far its rim lags behind its middle in wrapping
uniform float rounded = 0.0;  // 0 the item's own box .. 1 a ball
uniform float lumps = 0.0;  // jagged bulges, by this share of its size
uniform float seed = 0.0;
uniform float spikes = 0.0;  // 0 lumpy .. 1 those bulges blunt jags (the wisp)
uniform float pooled = 0.0;  // 1: the spread sheet is a ragged pool, its middle drawn up from it first
uniform vec3 wall = vec3(0.0);  // the way a door faces that the pool's on (0: none). `over` is the foot of it
uniform float poured = 0.0;  // the pool's middle: that far (metres) out along the ground from there, or below 0 up the door
uniform float smear = 0.0;  // the pool drawn out along `way`, by this share
uniform float flap = 1.0;  // how much the spread sheet ripples (0 still)
uniform float forward = 0.0;  // drawn this far (metres) toward the camera, clear of what it lies on or is round
uniform vec2 rock = vec2(0.0);  // tipped over (radians, along X and Z)

// How far the wrapped sheet is from the item's middle, in direction `d`.
float hug(vec3 d) {
	float p = mix(9.0, 2.0, rounded);
	vec3 q = abs(d) / (item_half + 0.035);
	float r = pow(pow(q.x, p) + pow(q.y, p) + pow(q.z, p), -1.0 / p);
	float jag = sin(dot(d, vec3(3.1, 2.3, -2.7)) + seed * 7.0) * sin(dot(d, vec3(-2.3, 3.5, 3.7)) + seed * 11.0);
	float spike = sin(dot(d, vec3(5.1, 3.7, -4.3)) + seed * 7.0) * sin(dot(d, vec3(-3.9, 5.9, 6.1)) + seed * 11.0);
	jag = mix(jag, pow(max(spike, 0.0), 1.5) * 1.6 - 0.15, spikes);
	// Cloth pulled tight: pleats running down it, deeper toward the ground.
	float round_it = atan(d.z, d.x);
	float pleat = abs(sin(round_it * 5.0 + 0.7 * sin(d.y * 3.0 + seed)));
	return r * (1.0 + lumps * jag - 0.16 * (1.0 - rounded) * (0.35 - 0.65 * min(d.y, 0.0)) * pow(1.0 - pleat, 2.0) * sin(acos(clamp(d.y, -1.0, 1.0))));
}

// A point of the spread sheet, from its middle (y off what it lies on), out in
// the world: on a door it clings to it, bending at its foot out over the ground.
vec3 lay(vec3 v) {
	if (wall == vec3(0.0)) {
		return over + v;
	}
	vec3 up = vec3(0.0, 1.0, 0.0);
	float down = poured + v.z;
	vec3 off = normalize(mix(wall, up, smoothstep(-0.08, 0.08, down)));
	return over + cross(up, wall) * v.x + wall * max(down, 0.0) + up * max(-down, 0.0) + off * max(v.y + 0.06, 0.012);
}

// How far round the item the sheet's swung, `s` of the way out to its rim (0..1).
float swung(float s) {
	return smoothstep(0.0, 1.0, clamp(wrapped * (1.0 + trail) - trail * s, 0.0, 1.0));
}

vec3 sheet(vec2 uv) {
	float a = uv.x * 2.0 * PI;
	float s = uv.y;
	vec2 round_it = vec2(cos(a), sin(a));

	// Square, the corners trailing, its edges flapping.
	float far = s * reach * mix(1.0, 1.0 / max(abs(round_it.x), abs(round_it.y)), 0.85 * s * (1.0 - pooled));
	far *= 1.0 + pooled * s * (0.13 * sin(a * 5.0 + TIME * 17.0) + 0.08 * sin(a * 8.0 - TIME * 11.0));
	vec3 flat_at = vec3(round_it.x * far, 0.0, round_it.y * far);
	flat_at.y = 0.09 * flap * s * sin(a * 5.0 + TIME * 26.0) - 0.42 * far * far;
	float along = dot(flat_at.xz, way);
	flat_at.y += along * sin(reared);
	flat_at.xz += way * along * (cos(reared) - 1.0 + smear);
	vec3 p = lay(flat_at);
	if (wall != vec3(0.0)) {
		round_it = cross(vec3(0.0, 1.0, 0.0), wall).xz * round_it.x + wall.xz * round_it.y;
	}

	if (wrapped > 0.0) {
		// Swung round the item, never through it.
		float t = swung(s);
		vec3 rel = p - item_at;
		float from = length(rel);
		float down = mix(acos(clamp(rel.y / max(from, 0.001), -1.0, 1.0)), s * PI, t);
		vec2 out_to = length(rel.xz) > 0.001 ? normalize(rel.xz) : round_it;
		out_to = normalize(mix(out_to, round_it, t) + round_it * 0.001);
		vec3 d = vec3(out_to.x * sin(down), cos(down), out_to.y * sin(down));
		p = item_at + d * mix(max(from, hug(d)), hug(d), t);
	}
	p.y = max(p.y, ground + 0.012);
	vec3 up = p - vec3(item_at.x, ground, item_at.z);
	p.xz += rock * up.y;
	return p;
}

// The sheet at `uv` (world, before the globe's bend) and which way it faces.
// `outward` is along it, away from its middle.
vec3 sheet_facing(vec2 uv, out vec3 n, out vec3 outward) {
	vec2 d = vec2(0.012, 0.02);
	uv.y = clamp(uv.y, 0.015, 0.985);
	vec3 p = sheet(uv);
	vec3 round_it = sheet(uv + vec2(d.x, 0.0)) - sheet(uv - vec2(d.x, 0.0));
	vec3 down = sheet(uv + vec2(0.0, d.y)) - sheet(uv - vec2(0.0, d.y));
	outward = length(down) > 1e-7 ? normalize(down) : vec3(0.0, 1.0, 0.0);
	n = cross(down, round_it);
	n = length(n) > 1e-7 ? -normalize(n) : vec3(0.0, 1.0, 0.0);
	return p;
}
