// The world shader for things that keep the hull outline (characters, and any
// prop that asks for it): the same as world_curved.gdshader, but smooth-shaded,
// and it marks the stencil so the screen-space world outline leaves them to
// their own outline.
// WorldCurve picks it; see scripts/world_curve.gd and screen_outline.gdshader.

shader_type spatial;
render_mode world_vertex_coords;
stencil_mode write, compare_always, 1;

// Lit by their smooth normals, not flat per triangle (see the body).
#define SMOOTH_SHADING
#include "res://shaders/world_curved_body.gdshaderinc"
