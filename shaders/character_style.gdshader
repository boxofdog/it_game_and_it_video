shader_type spatial;
// Temporary (render-style trial, see scripts/debug/render_style_swapper.gd).
// Vertex changes go through POSITION: writing VERTEX hides skinned meshes in
// the Compatibility renderer.
uniform vec4 albedo : source_color = vec4(1.0);
uniform float roughness = 0.85;
// Snap the shape to a grid this size (metres, in the character's own space).
uniform float grid_size = 0.0;
// Facets: light each triangle flat.
uniform bool flat_shade = false;
// Toon: three hard light bands instead of smooth shading.
uniform bool toon = false;

void vertex() {
	vec3 v = VERTEX;
	if (grid_size > 0.0) {
		v = round(v / grid_size) * grid_size;
	}
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(v, 1.0);
}

void fragment() {
	ALBEDO = albedo.rgb;
	ROUGHNESS = roughness;
	SPECULAR = 0.25;
	if (flat_shade) {
		vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
		NORMAL = dot(n, VIEW) < 0.0 ? -n : n;
	}
}

void light() {
	float d = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	if (toon) {
		d = d > 0.55 ? 1.0 : (d > 0.12 ? 0.55 : 0.15);
	}
	DIFFUSE_LIGHT += d * LIGHT_COLOR / PI;
}
