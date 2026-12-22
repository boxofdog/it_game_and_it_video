// The Imp's eyes shining through his own smoke. Black smoke over his black face
// doesn't show, so all it would do is put an eye out. Drawn once the smoke is
// down, only where smoke (stencil 3) is on top, and only through as much as
// drifts within `through` metres of his face: a hand, a wall or anyone in front
// still hides them, and so does his own head seen from behind. Chained after the eyes' own material by VoidHead.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
stencil_mode read, compare_equal, 3;

uniform vec3 core : source_color = vec3(1.0);
uniform float energy = 1.0;
uniform float through = 0.5;
uniform vec4 head = vec4(0.0);  // his head ball: its middle (world) and radius (VoidHead)

void vertex() {
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec4 nearer = PROJECTION_MATRIX * (view + vec4(0.0, 0.0, through, 0.0));
	POSITION = PROJECTION_MATRIX * view;
	POSITION.z = nearer.z / nearer.w * POSITION.w;  // the same spot on screen
}

void fragment() {
	if (VERTEX.z < (VIEW_MATRIX * vec4(head.xyz, 1.0)).z) discard;  // on the far side of his head
	ALBEDO = core * energy;
	ALPHA = 1.0;
}
