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
// Metres of ground the cloud texture spans, and the wind (metres a second).
const float CLOUD_SIZE = 64.0;
const vec2 CLOUD_DRIFT = vec2(0.5, 0.2);
// Share of the sun that gets straight through the thickest cloud, how soft a
// cloud's edge is (in noise), and how much of the sun a cloud holds back it
// scatters as soft light.
const float CLOUD_THROUGH = 0.2;
const float CLOUD_SOFT = 0.1;
const float CLOUD_GLOW = 0.35;
varying vec2 ground_xz;  // before the bend, so the clouds don't slide with it
// Facets this close to facing straight up (cosine) light as level ground.
const float LEVEL_GROUND = 0.996;
// Half the width (in lambert) over which a toon band edge fades.
const float BAND_SOFTNESS = 0.04;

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
	// Low-poly toon look: each triangle lit flat...
	vec3 facet = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	// Orthographic rays are parallel. A vector to the camera position
	// flips grazing facets at the horizon into the darkest toon band.
	vec3 toward_eye = PROJECTION_MATRIX[3][3] == 1.0 ? vec3(0.0, 0.0, 1.0) : VIEW;
	facet = dot(facet, toward_eye) < 0.0 ? -facet : facet;
	// ...as if the world were flat: undo the bend's tilt (view space).
	NORMAL = rotate_about(facet, normalize(mat3(VIEW_MATRIX) * bend_axis), bend);
	// Level ground lights as one plane. Left alone, the bend's tiny wobble in
	// its facets would speckle it between two bands whenever the sun's angle
	// puts flat ground near a band edge.
	vec3 up_view = normalize(mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0));
	if (dot(NORMAL, up_view) > LEVEL_GROUND) {
		NORMAL = up_view;
	}
}

// Three toon bands of the light: full, half, none (so shade and shadow are
// the ambient's colour alone). Each edge is eased over a little lambert, so a
// face the moving sun carries across one fades over instead of flipping.
float toon_band(float d) {
	float half_lit = smoothstep(0.12 - BAND_SOFTNESS, 0.12 + BAND_SOFTNESS, d);
	float full = smoothstep(0.55 - BAND_SOFTNESS, 0.55 + BAND_SOFTNESS, d);
	return half_lit * mix(0.55, 1.0, full);
}

// How much direct sun gets through the clouds here: 1 in a gap, down to
// CLOUD_THROUGH under thick cloud, easing across a cloud's soft edge.
float sun_through_clouds(vec2 xz, float time) {
	if (cloud_edge <= 0.0) {
		return 1.0;
	}
	float n = texture(cloud_tex, (xz + time * CLOUD_DRIFT) / CLOUD_SIZE).r;
	return mix(CLOUD_THROUGH, 1.0, smoothstep(cloud_edge - CLOUD_SOFT, cloud_edge + CLOUD_SOFT, n));
}

// ...in three hard bands (shadows included), with a hard-edged glint on
// shiny things like water.
void light() {
	float lambert = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	// Clouds dim the sun after banding, so their shadows stay soft; what they
	// hold back comes through as a soft glow, unbanded and unshadowed,
	// strongest on faces turned toward the sun.
	float through = 1.0;
	if (LIGHT_IS_DIRECTIONAL) {
		through = sun_through_clouds(ground_xz, TIME);
		float wrap = clamp(dot(NORMAL, LIGHT) * 0.5 + 0.5, 0.0, 1.0);
		DIFFUSE_LIGHT += (1.0 - through) * CLOUD_GLOW * wrap * LIGHT_COLOR / PI;
	}
	// Band first, then fade the shadow out: fading before banding would turn
	// half-faded shadow into hard-edged stripes.
	float fade = smoothstep(shadow_fade_start, shadow_fade_end, abs(bend));
	float d = mix(toon_band(lambert * ATTENUATION), toon_band(lambert), fade);
	float shadow = mix(ATTENUATION, 1.0, fade) * through;
	DIFFUSE_LIGHT += d * through * LIGHT_COLOR / PI;
	if (ROUGHNESS < 0.4) {
		float glint = pow(clamp(dot(reflect(-LIGHT, NORMAL), VIEW), 0.0, 1.0), 2.0 / max(ROUGHNESS * ROUGHNESS, 0.002));
		SPECULAR_LIGHT += step(0.5, glint * shadow) * LIGHT_COLOR * SPECULAR_AMOUNT * 0.5;
	}
}
