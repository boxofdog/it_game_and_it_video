// The see-through preview of something being placed (EntityPlacer): flat,
// translucent purple, its box edges drawn brighter so its shape reads, a slow
// shimmer, and a red tint where it can't go. It bends round the tiny globe
// like the rest of the world, so it lands exactly where the solid thing will.

shader_type spatial;
render_mode world_vertex_coords, unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

#include "res://shaders/placement_ghost.gdshaderinc"
