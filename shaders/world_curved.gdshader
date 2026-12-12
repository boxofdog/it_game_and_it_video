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

global uniform vec3 curve_origin;
global uniform vec3 curve_forward;
global uniform float curve_radius; // 0 or less = flat world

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

vec3 rotate_about(vec3 v, vec3 axis, float a) {
	// Rodrigues' rotation formula
	return v * cos(a) + cross(axis, v) * sin(a) + axis * dot(axis, v) * (1.0 - cos(a));
}

void vertex() {
	UV = UV * uv1_scale.xy + uv1_offset.xy;

	if (curve_radius > 0.0) {
		vec3 up = vec3(0.0, 1.0, 0.0);
		vec3 fwd = normalize(vec3(curve_forward.x, 0.0, curve_forward.z));
		vec3 right = normalize(cross(fwd, up));

		vec3 rel = VERTEX - curve_origin;
		float s = dot(rel, fwd);          // distance "up the screen" along the ground
		float h = rel.y;                  // height above the curve origin
		vec3 lateral = rel - fwd * s - up * h;

		float theta = s / curve_radius;   // how far round the globe we are
		float r = curve_radius + h;
		VERTEX = curve_origin + lateral + fwd * (sin(theta) * r) + up * (cos(theta) * r - curve_radius);

		NORMAL = rotate_about(NORMAL, right, -theta);
		TANGENT = rotate_about(TANGENT, right, -theta);
		BINORMAL = rotate_about(BINORMAL, right, -theta);
	}
}

void fragment() {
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
}
