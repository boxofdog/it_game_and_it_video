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
varying float ground_height;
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
const float SHINY = 0.4;
global uniform float dew;
uniform bool terrain_dew = false;
// Moisture and the local tilt of wet grass, passed from fragment to light.
varying float wetness;
varying vec3 wet_normal;
const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);
// Facets this close to facing straight up (cosine) light as level ground.
const float LEVEL_GROUND = 0.996;
#ifdef SMOOTH_SHADING
const bool SMOOTH_NORMALS = true;
#else
const bool SMOOTH_NORMALS = false;
#endif
// Give rounded silhouettes room for a few rows of alternating shades.
const float BAND_WIDTH = SMOOTH_NORMALS ? 0.105 : 0.06;
const float EDGE_CONTRAST = 0.65;

void vertex() {
	UV = UV * uv1_scale.xy + uv1_offset.xy;
	ground_xz = VERTEX.xz;
	ground_height = VERTEX.y;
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
#ifndef SMOOTH_SHADING
	// WorldGrid packs dryness in vertex alpha. Reuse the seamless noise at
	// fixed terrain coordinates, independent of the drifting cloud shadows.
	wetness = 0.0;
	wet_normal = vec3(0.0, 1.0, 0.0);
	if (terrain_dew && map_view.x < 1.0 && dew > 0.0 && COLOR.a < 1.0) {
		float patchiness = texture(cloud_tex, ground_xz / 13.0).r;
		vec2 grain = vec2(texture(cloud_tex, ground_xz / 0.81).r,
				texture(cloud_tex, ground_xz.yx / 0.63 + 0.37).r) - 0.5;
		float detail = 1.0 - smoothstep(0.025, 0.085, length(fwidth(ground_xz)));
		grain *= detail;
		wetness = dew * (1.0 - COLOR.a) * smoothstep(0.18, 0.72, patchiness + grain.y * 0.32);
		wet_normal = normalize(vec3(grain.x, 1.0, grain.y));
		ALBEDO *= 1.0 - wetness * 0.27;
	}
#endif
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
	// At altitude lose cast shadows and use the meshes' own pigments.
	// A fixed light across the facets keeps roofs and tree crowns readable.
	if (map_view.x > 0.0) {
		vec3 pigment = ALBEDO;
		float relief = dot(NORMAL, normalize(vec3(-0.55, 0.7, 0.65)));
		if (terrain_dew) {
			float level = (ground_height - map_view.y) / max(0.01, map_view.z);
			pigment *= mix(vec3(0.65, 0.89, 0.58), vec3(0.98, 1.15, 0.67), clamp(level, 0.0, 3.0));
			if (COLOR.a > 0.95) {
				pigment *= vec3(1.48, 0.92, 0.73);
				// A top-down view hides the risers. Ink alternate treads
				// by their real height, leaving sloping ramps continuous.
				if (dot(NORMAL, up_view) > LEVEL_GROUND && abs(level - round(level)) > 0.01) {
					pigment *= mix(0.44, 1.2, mod(round(level * map_view.w), 2.0));
				}
			}
		} else if (occlusion_fade) {
			float canopy = smoothstep(3.0, 11.0, ground_height - map_view.y);
			pigment *= vec3(0.39, 0.74, 0.84) * (0.62 + 0.45 * canopy + 0.12 * relief);
		} else if (use_vertex_color && roughness < SHINY) {
			// Water already carries depth in the mesh's interpolated colours.
			pigment = floor(pigment * 14.0 + 0.5) / 14.0 * vec3(0.34, 1.04, 1.35);
		} else {
			pigment *= 0.84 + 0.21 * sign(relief - 0.5);
		}
		EMISSION = mix(EMISSION, pigment, map_view.x);
		ALBEDO *= 1.0 - map_view.x;
		SPECULAR *= 1.0 - map_view.x;
	}
#endif
}

// Keep the average brightness while choosing how distinctly the two shades read.
float edge_coverage(float coverage, float threshold, float contrast) {
	return mix(coverage, step(threshold, coverage), contrast);
}

float sun_through_clouds(vec2 xz, float time, float threshold) {
	if (cloud_edge <= 0.0) {
		return 1.0;
	}
	float n = texture(cloud_tex, (xz + time * CLOUD_DRIFT) / CLOUD_SIZE).r;
	float gap = smoothstep(cloud_edge - CLOUD_SOFT, cloud_edge + CLOUD_SOFT, n);
	return mix(CLOUD_THROUGH, 1.0, edge_coverage(gap, threshold, EDGE_CONTRAST));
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

// Three toon bands. A moving sun changes the whole of a flat face at once:
// use the average coverage there. Lamps and curved surfaces have spatial
// gradients where ordered texture helps describe the edge.
float toon_band(float d, float threshold, bool spatial_edge) {
	vec2 coverage = clamp((d - vec2(0.12, 0.55)) / (2.0 * BAND_WIDTH) + 0.5, 0.0, 1.0);
	if (spatial_edge) {
		float contrast = SMOOTH_NORMALS ? 1.0 : EDGE_CONTRAST;
		coverage.x = edge_coverage(coverage.x, threshold, contrast);
		coverage.y = edge_coverage(coverage.y, threshold, contrast);
	}
	return dot(coverage, vec2(0.55, 0.45));
}

void light() {
	float dither = bayer4(dither_pixel(world_pos, INV_VIEW_MATRIX, FRAGCOORD.xy));  // 0..1
	float lambert = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float through = 1.0;  // share of the sun the clouds let through
	float falloff = 1.0;  // a lamp's fall-off with distance, into the bands
	float shadow = 1.0;   // the sun's cast shadow, dithered across its soft edge
	if (LIGHT_IS_DIRECTIONAL) {
		through = sun_through_clouds(ground_xz, TIME, dither);
		// What the clouds hold back they scatter as light from the whole sky,
		// in the clouds' colour whatever the sun's: unshadowed, strongest on
		// faces turned up.
		vec3 sky_up = normalize(mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0));
		float up = dot(NORMAL, sky_up);
		vec3 sky_light = dot(LIGHT_COLOR, LUMA) * cloud_color.rgb;
		float sky_band = toon_band(up * 0.5 + 0.5, dither, SMOOTH_NORMALS);
		DIFFUSE_LIGHT += (1.0 - through) * CLOUD_GLOW * sky_band * sky_light / PI;
		// Use a lighter stipple for the broad fade around the globe.
		float fade = smoothstep(shadow_fade_start, shadow_fade_end, abs(bend));
		float edge = edge_coverage(ATTENUATION, dither, EDGE_CONTRAST);
		shadow = mix(edge, 1.0, edge_coverage(fade, dither, 0.24));
#ifndef SMOOTH_SHADING
		if (wetness > 0.0) {
			// A cool grazing reflection under cloud, a narrower sun reflection in gaps.
			// Only the reflection follows the blades. Keep the ground's flat toon bands.
			float grazing = 1.0 - clamp(dot(wet_normal, camera_back), 0.0, 1.0);
			float sheen = 0.025 + 0.18 * grazing * grazing * grazing;
			vec3 sun_dir = mat3(INV_VIEW_MATRIX) * LIGHT;
			float alignment = clamp(dot(wet_normal, normalize(sun_dir + camera_back)), 0.0, 1.0);
			float direct = pow(alignment, 28.0) * through * shadow;
			SPECULAR_LIGHT += wetness * (sheen * mix(sky_light, LIGHT_COLOR, through) + 0.17 * direct * LIGHT_COLOR) / PI;
		}
#endif
	} else {
		falloff = ATTENUATION;
	}
	float d = toon_band(lambert * falloff, dither, SMOOTH_NORMALS || !LIGHT_IS_DIRECTIONAL) * shadow * through;
	DIFFUSE_LIGHT += d * LIGHT_COLOR / PI;
	if (ROUGHNESS < SHINY && map_view.x < 1.0) {
		float glint = pow(clamp(dot(reflect(-LIGHT, NORMAL), VIEW), 0.0, 1.0), 2.0 / max(ROUGHNESS * ROUGHNESS, 0.002));
		SPECULAR_LIGHT += step(0.5, glint * shadow * through) * LIGHT_COLOR * SPECULAR_AMOUNT * 0.5;
	}
}
