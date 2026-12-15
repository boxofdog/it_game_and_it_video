// The "tiny globe" world shader.
//
// Bends every vertex around an invisible cylinder that lies sideways across
// the screen (its axis runs along the camera's left/right). Things further up
// the screen tilt away and drop down, things near the bottom tilt toward you,
// so walking "north" looks like walking over the top of a little planet.
//
// It's purely visual: physics and gameplay stay on a flat world.
// The curve settings are global shader uniforms driven by IsoCamera.
//
// You normally never assign this by hand: WorldCurve (an autoload) swaps it
// onto every StandardMaterial3D in the game automatically at runtime, copying
// colour / texture / emission over, so Blockbench imports Just Work.

shader_type spatial;
render_mode world_vertex_coords;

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

void vertex() {
	UV = UV * uv1_scale.xy + uv1_offset.xy;
	float theta;
	vec3 right;
	VERTEX = curve_point(VERTEX, theta, right);
	bend = theta;
	bend_axis = right;
	NORMAL = rotate_about(NORMAL, right, -theta);
	TANGENT = rotate_about(TANGENT, right, -theta);
	BINORMAL = rotate_about(BINORMAL, right, -theta);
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
}

float toon_band(float d) {
	return d > 0.55 ? 1.0 : (d > 0.12 ? 0.55 : 0.15);
}

// ...in three hard bands (shadows included), with a hard-edged glint on
// shiny things like water.
void light() {
	float lambert = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	// Band first, then fade the shadow out: fading before banding would turn
	// half-faded shadow into hard-edged stripes.
	float fade = smoothstep(shadow_fade_start, shadow_fade_end, abs(bend));
	float d = mix(toon_band(lambert * ATTENUATION), toon_band(lambert), fade);
	float shadow = mix(ATTENUATION, 1.0, fade);
	DIFFUSE_LIGHT += d * LIGHT_COLOR / PI;
	if (ROUGHNESS < 0.4) {
		float glint = pow(clamp(dot(reflect(-LIGHT, NORMAL), VIEW), 0.0, 1.0), 2.0 / max(ROUGHNESS * ROUGHNESS, 0.002));
		SPECULAR_LIGHT += step(0.5, glint * shadow) * LIGHT_COLOR * SPECULAR_AMOUNT * 0.5;
	}
}
