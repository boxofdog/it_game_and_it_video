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
// Its body lives in world_curved_body.gdshaderinc.

shader_type spatial;
render_mode world_vertex_coords;

#include "res://shaders/world_curved_body.gdshaderinc"
