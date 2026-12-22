// A blob of the Imp's void smoke, shared by its three passes so they always
// agree on its shape: the pitch-black core (void_puff.gdshader), the dithered
// purple rim round it (void_puff_rim.gdshader) and its patch in the
// world-outline prohibition (void_puff_mask.gdshader).
//
// Each is a camera-facing quad with a ragged, slowly writhing edge. The
// instance's Y axis is the way it's stretched (longer than 1: drawn out).
// Custom data: r: how lit a hair strand is, or 1 for a loose blob that swells
// slowly; g: age, 0..1; b: 1 for loose smoke, 0 for hair; a: seed.
// Define INK_RIM before including to leave room round the blob for the rim.

global uniform float pixel_world_size;
uniform float quad_size = 0.22;  // the quad's size before scaling (VoidHead)
uniform float rim_pixels = 3.0;
varying float seed;
varying float rim;  // its rim's width, in screen pixels
varying vec2 at;  // from its middle, in screen pixels
varying vec2 reach;  // its half size, in screen pixels

// Loose smoke's size over its life: bursts out nearly at once, or (`slow`)
// swells from a single pixel; then dwindles to nothing.
float size_at(float age, float slow) {
	float swell = mix(mix(0.3, 1.0, smoothstep(0.0, 0.14, age)), smoothstep(0.0, 0.5, age), slow);
	return swell * (1.0 + 0.2 * age) * pow(1.0 - smoothstep(mix(0.35, 0.55, slow), 1.0, age), 0.7);
}

void vertex() {
	seed = INSTANCE_CUSTOM.a;
	bool loose = INSTANCE_CUSTOM.b > 0.5;
	float size = length(MODEL_MATRIX[0].xyz) * (loose ? size_at(INSTANCE_CUSTOM.g, INSTANCE_CUSTOM.r) : 1.0);
	vec2 up = (VIEW_MATRIX * vec4(MODEL_MATRIX[1].xyz, 0.0)).xy;
	float drawn_out = max(length(up), 0.001);
	up /= drawn_out;
	float radius = max(size * quad_size * 0.5 / pixel_world_size, 0.6);
	reach = radius * vec2(1.0, max(drawn_out, 0.6));
	// A lit strand's rim flares wider; a speck's is thinner.
	rim = rim_pixels * (loose ? 1.0 : 1.0 + INSTANCE_CUSTOM.r) * clamp(radius / 6.0, 0.35, 1.0);
	at = sign(VERTEX.xy) * (reach
#ifdef INK_RIM
		+ rim
#endif
		);
	vec2 across = (vec2(up.y, -up.x) * at.x + up * at.y) * pixel_world_size;
	VERTEX = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz + vec3(across, 0.0);
	MODELVIEW_MATRIX = mat4(1.0);
}

// How far outside the blob's edge a pixel is, in screen pixels (negative: inside).
float outside(vec2 p, vec2 half_size, float which, float time) {
	vec2 q = p / half_size;
	float r = max(length(q), 0.001);
	float th = atan(q.y, q.x);
	float edge = 0.76 + 0.11 * sin(th * 3.0 + which * 40.0 + time * 1.6) + 0.06 * sin(th * 5.0 - which * 70.0 - time * 2.3);
	return length(p) * (1.0 - edge / r);
}
