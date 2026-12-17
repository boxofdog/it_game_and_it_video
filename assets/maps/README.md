# Maps

A level's ground is painted as two small PNG images. **1 pixel = 1 tile = 1 metre.**
Top of the image is north. Both images must be the same size.

The current level is the **test range** (`test_range_height.png`, `test_range_ground.png`,
46 × 48): a plateau and cliff with a slope and stairs, a river with a waterfall, a lake
edge, a forest enclosure, and open ground for the wall, blank house and villager placed in
[its scene](../../scenes/levels/test_range.tscn). Its lake and forest are painted, so they
never move; a village can instead let the game generate them (see "The wilds" below).
The game camera looks north-west: keep forest north and west of anything you'll want to see.

Open them in Photoshop, zoom way in, and paint with the **Pencil tool** (hard edges, no
anti-aliasing). Save as PNG, switch back to Godot, and the village rebuilds itself.

## `…_height.png`: how high each tile is

Use the `HEIGHT_LEGEND` RGB values in [WorldGrid](../../scripts/world_grid.gd#L36-L43). Each entry names its level or ramp.

Cliffs appear automatically wherever two levels meet. Players can't climb or fall off them.

**Ramps:** paint a straight strip of magenta that runs *from* a tile on one level *to* a tile
on the next level up. The game works out the direction itself. Two tiles long feels good
(that's how the starter ramps are drawn); wider ramps are just several strips side by side.
A ramp that doesn't connect two neighbouring levels is shown as flat path, and Godot prints
a warning telling you which tile.

**Stairs:** exactly like ramps, but paint the strip in the `stairs` colour (cyan). They walk
like a ramp and are drawn as steps (about `stair_rise` tall each, set on the WorldGrid).


## `…_ground.png`: what's on top

Transparent = grass. Paint on top with:

Use the `GROUND_LEGEND` RGB values in [WorldGrid](../../scripts/world_grid.gd#L44-L50): path, sand, water, and the painted `lake` (shelving deeper away from its shore, wadeable until it's deadly) and `forest` (impassable, with trees). Painted lake and forest carry on past the map's edge.

Painted water (ponds, streams) is carved *down into* whatever level it's on, and can't be
walked into. A stream on level 1 that meets water on level 0 makes a waterfall.

The colours don't have to be exact: each pixel snaps to the closest legend colour.

## The wilds (procedural)

Select the **WorldGrid** node in the level to find these under *Wilds (procedural)*:

- **Generate Lake** / **Generate Forest**: off in the test range, which paints its own.

- **World Seed**: the number that decides the lake and forest. Same seed, same world.
  Click **Reroll lake & forest** to try a new one (you'll see it change right in the editor).
- **Randomize Seed On Start**: a fresh world every time the game launches.
- **Lake Size**, **Lake Shelf Slope** (how quickly it gets deep), **Deadly Depth**.
- **Forest Depth Min/Max** (how far it reaches in), **Forest Density**, **Lone Tree Density**.
- **Tree Mesh**: drop a Blockbench tree's mesh in here to replace the placeholder fir everywhere.

To protect objects from generation, use the `keep_clear` group and optional `keep_clear_radius` metadata; see [WorldGenerator](../../scripts/world_generator.gd).

## Tips
- Houses, trees and other objects aren't in the maps. They're placed in the level scene,
  so if you reshape the land under them, nudge them in Godot afterwards.
- Want a bigger village? Resize **both** images (canvas size, not image size!) and keep painting.
- You can see the tiles while you work: the WorldGrid's *Show Tile Checker* option draws a faint
  checkerboard. Switch it off in the Inspector when you want the clean look.
