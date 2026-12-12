# Island maps

The island is painted as two small PNG images. **1 pixel = 1 tile = 1 metre.**
Top of the image is north. Both images must be the same size (currently 64 × 64).

Open them in Photoshop, zoom way in, and paint with the **Pencil tool** (hard edges, no
anti-aliasing). Save as PNG, switch back to Godot, and the island rebuilds itself.

## `island_height.png`: how high each tile is

| Colour | RGB | Meaning |
|---|---|---|
| ![](https://placehold.co/16x16/3C7830/3C7830.png) dark green | 60, 120, 48 | Level 0 (ground level) |
| ![](https://placehold.co/16x16/64A046/64A046.png) green | 100, 160, 70 | Level 1 |
| ![](https://placehold.co/16x16/8CC864/8CC864.png) light green | 140, 200, 100 | Level 2 |
| ![](https://placehold.co/16x16/B4F082/B4F082.png) pale green | 180, 240, 130 | Level 3 |
| ![](https://placehold.co/16x16/FF00FF/FF00FF.png) magenta | 255, 0, 255 | Ramp |

Cliffs appear automatically wherever two levels meet. Players can't climb or fall off them.

**Ramps:** paint a straight strip of magenta that runs *from* a tile on one level *to* a tile
on the next level up. The game works out the direction itself. Two tiles long feels good
(that's how the starter ramps are drawn); wider ramps are just several strips side by side.
A ramp that doesn't connect two neighbouring levels is shown as flat path, and Godot prints
a warning telling you which tile.

## `island_ground.png`: what's on top

Transparent = grass. Paint on top with:

| Colour | RGB | Meaning |
|---|---|---|
| ![](https://placehold.co/16x16/C8AA78/C8AA78.png) tan | 200, 170, 120 | Path |
| ![](https://placehold.co/16x16/F0DC96/F0DC96.png) pale yellow | 240, 220, 150 | Sand |
| ![](https://placehold.co/16x16/2050A0/2050A0.png) blue | 32, 80, 160 | Water |

Water is carved *down into* whatever level it's painted on, so a river on level 1 sits in a
channel in the plateau, and where it meets water on level 0 you get a waterfall.
The sea is just water painted on level 0 around the edge.

The colours don't have to be exact: each pixel snaps to the closest legend colour.

## Tips
- Houses, trees and other objects aren't in the maps. They're placed in the level scene,
  so if you reshape the land under them, nudge them in Godot afterwards.
- Want a bigger island? Resize **both** images (canvas size, not image size!) and keep painting.
- You can see the tiles while you work: the WorldGrid's *Show Tile Checker* option draws a faint
  checkerboard. Switch it off in the Inspector when you want the clean look.
