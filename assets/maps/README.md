# Village maps

The village is painted as two small PNG images. **1 pixel = 1 tile = 1 metre.**
Top of the image is north. Both images must be the same size (currently 80 × 80).

**The lake and the forest are not in these images.** They're generated on top by the game
(see "The wilds" below), so just paint the village: its levels, ramps, paths and any ponds.
Leave a margin of about 12 tiles around the edge for the forest to grow into.

Open them in Photoshop, zoom way in, and paint with the **Pencil tool** (hard edges, no
anti-aliasing). Save as PNG, switch back to Godot, and the village rebuilds itself.

## `village_height.png`: how high each tile is

Use the `HEIGHT_LEGEND` RGB values in [WorldGrid](../../scripts/world_grid.gd#L34-L40). Each entry names its level or ramp.

Cliffs appear automatically wherever two levels meet. Players can't climb or fall off them.

**Ramps:** paint a straight strip of magenta that runs *from* a tile on one level *to* a tile
on the next level up. The game works out the direction itself. Two tiles long feels good
(that's how the starter ramps are drawn); wider ramps are just several strips side by side.
A ramp that doesn't connect two neighbouring levels is shown as flat path, and Godot prints
a warning telling you which tile.

**Stairs:** exactly like ramps, but paint the strip in the `stairs` colour (cyan). They walk
like a ramp and are drawn as steps (about `stair_rise` tall each, set on the WorldGrid).
The starter flight sits just east of the south ramp.

## `village_ground.png`: what's on top

Transparent = grass. Paint on top with:

Use the `GROUND_LEGEND` RGB values in [WorldGrid](../../scripts/world_grid.gd#L41-L45).

Painted water (ponds, streams) is carved *down into* whatever level it's on, and can't be
walked into. A stream on level 1 that meets water on level 0 makes a waterfall.

The colours don't have to be exact: each pixel snaps to the closest legend colour.

## The wilds (procedural)

Select the **WorldGrid** node in the level to find these under *Wilds (procedural)*:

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
