shader_type canvas_item;
render_mode unshaded;

// The forest and water continue past the playable grid. Feather their outer
// apron to ink before the ends of the meshes come into view on wide screens.
global uniform vec4 map_view;
uniform vec2 span;
uniform vec2 extent;
uniform float margin;

void fragment() {
	vec2 p = abs(UV - 0.5) * span - 0.5 * extent;
	float outside = length(max(p, vec2(0.0)));
	float edge = smoothstep(0.0, max(margin - 1.0, 0.1), outside);
	COLOR.rgb = mix(COLOR.rgb, vec3(0.05, 0.13, 0.15), edge * map_view.x);
}
