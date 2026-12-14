shader_type spatial;
// Temporary (render-style trial): a dark outline drawn from the back faces,
// pushed out along the normals and back behind the body.
render_mode unshaded, cull_front;
uniform vec4 color : source_color = vec4(0.09, 0.07, 0.07, 1.0);
uniform float width = 0.01;

void vertex() {
	vec4 view_pos = MODELVIEW_MATRIX * vec4(VERTEX + NORMAL * width, 1.0);
	view_pos.z -= 0.08;
	POSITION = PROJECTION_MATRIX * view_pos;
}

void fragment() {
	ALBEDO = color.rgb;
}
