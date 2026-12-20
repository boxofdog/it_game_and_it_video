// The body of the world shader, shared by world_curved.gdshader and its
// hull-outlined twin world_curved_hull.gdshader (which also marks the stencil).

#include "res://shaders/world_curve.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, filter_nearest_mipmap, repeat_enable, hint_default_white;
uniform vec3 uv1_scale = vec3(1.0);
uniform vec3 uv1_offset = vec3(0.0);
uniform float roughness : hint_range(0.0, 1.0) = 1.0;
uniform float specular : hint_range(0.0, 1.0) = 0.5;
uniform vec3 emission : source_color = vec3(0.0);
uniform float emission_energy = 0.0;
uniform float alpha_scissor : hint_range(0.0, 1.0) = 0.5;
uniform bool use_vertex_color = false;
// Things like trees dither away when they're between the camera and the player.
uniform bool occlusion_fade = false;
uniform float occlusion_radius = 1.8;

varying vec3 world_pos;
// How far round the globe this point was bent, and about which axis: used to
// light it as if the world were flat (the bend is a look, not a lighting change).
varying float bend;
varying vec3 bend_axis;
// Shadows fade out where the bend gets steep: the sun doesn't bend with the
// world, so steeply bent ground would shade itself in bands that follow you.
uniform float shadow_fade_start = 0.12;
uniform float shadow_fade_end = 0.3;
// Cloud shadows drifting over the world: LightingRig sets the noise they are
// cut from and the level below which ground lies under cloud (0 or less: a
// clear sky).
global uniform float cloud_edge;
global uniform sampler2D cloud_tex : filter_linear, repeat_enable;
// The colour of the light the clouds scatter (LightingPreset.cloud_color).
global uniform vec4 cloud_color : source_color;
// Metres of ground the cloud texture spans, and the wind (metres a second).
const float CLOUD_SIZE = 64.0;
const vec2 CLOUD_DRIFT = vec2(0.5, 0.2);
// Share of the sun that gets straight through a cloud (leaving only a ghost of
// an object's shadow under it), how wide a cloud's dithered edge is (in
// noise), and how much of the sun a cloud holds back it scatters as grey sky
// light. At full cover (a blanket) the scattered light is nearly all there is.
const float CLOUD_THROUGH = 0.08;
const float CLOUD_SOFT = 0.03;
const float CLOUD_GLOW = 0.5;
varying vec2 ground_xz;  // before the bend, so the clouds don't slide with it
// Below this roughness a surface is shiny: it glints in the sun, and dew
// doesn't bead on it (water already mirrors the sky).
const float SHINY = 0.4;
// Dew (0..1, LightingPreset.dew) on matte ground facing up within DEW_LEVEL
// (cosine): at full dew DEW_SHARE of its pixels catch the sky's light at
// DEW_BRIGHT, each lit DEW_ON of the time, blinking every 1 / DEW_RATE seconds.
global uniform float dew;
const float DEW_LEVEL = 0.9;
const float DEW_SHARE = 0.009;
const float DEW_BRIGHT = 0.8;
const float DEW_ON = 0.6;
const float DEW_RATE = 0.35;
const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);
// Facets this close to facing straight up (cosine) light as level ground.
const float LEVEL_GROUND = 0.996;
// Half the width (in lambert) over which a toon band edge dithers.
const float BAND_DITHER = 0.06;

void vertex() {
	UV = UV * uv1_scale.xy + uv1_offset.xy;
	ground_xz = VERTEX.xz;
	float theta;
	vec3 right;
	VERTEX = curve_point(VERTEX, theta, right);
	bend = theta;
	bend_axis = right;
	NORMAL = rotate_about(NORMAL, right, -theta);
	world_pos = VERTEX;
}

void fragment() {
	// Only in the main camera's view (not when drawing shadows, or the shadows get holes)
	if (occlusion_fade && is_main_view(CAMERA_POSITION_WORLD) && occluding_player(world_pos, FRAGCOORD.xy, occlusion_radius)) {
		discard;
	}
	vec4 tex = texture(albedo_texture, UV);
	ALBEDO = albedo.rgb * tex.rgb;
	if (use_vertex_color) {
		ALBEDO *= COLOR.rgb;
	}
	ALPHA = albedo.a * tex.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	ROUGHNESS = roughness;
	SPECULAR = specular;
	EMISSION = emission * emission_energy;
#ifdef SMOOTH_SHADING
	// Characters: their smooth normals, so the bands fall in clean shapes
	// across the body instead of picking out every triangle...
	vec3 facet = normalize(NORMAL);
#else
	// Low-poly toon look: each triangle lit flat...
	vec3 facet = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	// Orthographic rays are parallel. A vector to the camera position
	// flips grazing facets at the horizon into the darkest toon band.
	vec3 toward_eye = PROJECTION_MATRIX[3][3] == 1.0 ? vec3(0.0, 0.0, 1.0) : VIEW;
	facet = dot(facet, toward_eye) < 0.0 ? -facet : facet;
#endif
	// ...as if the world were flat: undo the bend's tilt (view space).
	NORMAL = rotate_about(facet, normalize(mat3(VIEW_MATRIX) * bend_axis), bend);
#ifndef SMOOTH_SHADING
	// Level ground lights as one plane. Left alone, the bend's tiny wobble in
	// its facets would speckle it between two bands whenever the sun's angle
	// puts flat ground near a band edge.
	vec3 up_view = normalize(mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0));
	if (dot(NORMAL, up_view) > LEVEL_GROUND) {
		NORMAL = up_view;
	}
#endif
}

// How much direct sun gets through the clouds here: 1 in a gap, CLOUD_THROUGH
// under cloud, dithered across a cloud's edge (`t`: this pixel's dither
// threshold, -1..1).
float sun_through_clouds(vec2 xz, float time, float t) {
	if (cloud_edge <= 0.0) {
		return 1.0;
	}
	float n = texture(cloud_tex, (xz + time * CLOUD_DRIFT) / CLOUD_SIZE).r;
	return n > cloud_edge + CLOUD_SOFT * t ? 1.0 : CLOUD_THROUGH;
}

// The pixel that picks the dither threshold. The world's pattern is pinned to
// the world (its displayed position measured along the screen in low-res
// pixels), so it holds still as the camera moves; characters' is pinned to
// the screen, which the camera keeps steady on the player.
vec2 dither_pixel(vec3 pos, mat4 inv_view, vec2 frag) {
#ifdef SMOOTH_SHADING
	return frag;
#else
	return vec2(dot(pos, inv_view[0].xyz), -dot(pos, inv_view[1].xyz)) / pixel_world_size;
#endif
}

// A steady random number (0..1) for a pixel cell (hash without sine, so it
// holds up far from the origin).
float cell_hash(vec2 cell) {
	vec3 p = fract(vec3(cell.xyx) * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

// Three hard toon bands of the light: full, half, none (so shade and shadow
// are the ambient's colour alone). Each edge dithers between its two bands
// over BAND_DITHER of lambert (`t`: this pixel's threshold, -1..1), so a
// gradient across one, or the whole ground as the sun carries it over,
// becomes a pixel dither rather than a smooth ramp.
float toon_band(float d, float t) {
	float edge_dither = BAND_DITHER * t;
	return step(0.12 + edge_dither, d) * mix(0.55, 1.0, step(0.55 + edge_dither, d));
}

// Lit in the hard bands, every soft edge (cast shadows, band edges, cloud
// edges, lamp falloff) dithered in pixels; with a hard-edged glint on shiny
// things like water.
void light() {
	float dither = bayer4(dither_pixel(world_pos, INV_VIEW_MATRIX, FRAGCOORD.xy));  // 0..1
	float t = dither * 2.0 - 1.0;
	float lambert = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float through = 1.0;  // share of the sun the clouds let through
	float falloff = 1.0;  // a lamp's fall-off with distance, into the bands
	float shadow = 1.0;   // the sun's cast shadow, dithered across its soft edge
	if (LIGHT_IS_DIRECTIONAL) {
		through = sun_through_clouds(ground_xz, TIME, t);
		// What the clouds hold back they scatter as light from the whole sky,
		// in the clouds' colour whatever the sun's: unshadowed, strongest on
		// faces turned up.
		vec3 sky_up = normalize(mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0));
		float up = dot(NORMAL, sky_up);
		vec3 sky_light = dot(LIGHT_COLOR, LUMA) * cloud_color.rgb;
		DIFFUSE_LIGHT += (1.0 - through) * CLOUD_GLOW * toon_band(clamp(up * 0.5 + 0.5, 0.0, 1.0), t) * sky_light / PI;
#ifndef SMOOTH_SHADING
		// Dew: a few pixels of level ground mirror the sky, each blinking on
		// its own beat.
		if (dew > 0.0 && up > DEW_LEVEL && ROUGHNESS >= SHINY) {
			float seed = cell_hash(floor(dither_pixel(world_pos, INV_VIEW_MATRIX, FRAGCOORD.xy)));
			float glint = step(1.0 - DEW_SHARE * dew, seed) * step(1.0 - DEW_ON, fract(TIME * DEW_RATE + seed * 97.0));
			SPECULAR_LIGHT += glint * DEW_BRIGHT * sky_light / PI;
		}
#endif
		// Shadows thin out (dithered) where the bend gets steep.
		float fade = smoothstep(shadow_fade_start, shadow_fade_end, abs(bend));
		shadow = max(step(dither, ATTENUATION), step(dither, fade));
	} else {
		falloff = ATTENUATION;
	}
	float d = toon_band(lambert * falloff, t) * shadow * through;
	DIFFUSE_LIGHT += d * LIGHT_COLOR / PI;
	if (ROUGHNESS < SHINY) {
		float glint = pow(clamp(dot(reflect(-LIGHT, NORMAL), VIEW), 0.0, 1.0), 2.0 / max(ROUGHNESS * ROUGHNESS, 0.002));
		SPECULAR_LIGHT += step(0.5, glint * shadow * through) * LIGHT_COLOR * SPECULAR_AMOUNT * 0.5;
	}
}
