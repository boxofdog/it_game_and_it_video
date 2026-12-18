// The placement ghost for things sunk into the ground (a pond): the same
// see-through purple, seen through the ground over it (but not through
// anything standing in front) as a hole would look (the near side culled),
// darker the deeper it goes, with a bright line where it meets the ground and
// round its floor.

shader_type spatial;
render_mode world_vertex_coords, unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

#include "res://shaders/placement_ghost.gdshaderinc"
