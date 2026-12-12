# Technical reference

Implementation details, not a second status tracker. For current completion status see [Milestones](MILESTONES.md); for creative intent see [Design](DESIGN.md).

## Rendering and camera
- Orthographic iso camera, rotatable in 45° steps (Q / E). Angle, zoom and follow speed are tweakable in the Inspector.
- 3D renders at 1/3 resolution (640×360 at 1080p) with crisp nearest-neighbour upscaling.
  UI renders separately at full resolution so text stays sharp.
- Pixel-snapped camera with sub-pixel image sliding, so camera motion doesn't make the pixels shimmer.
- Tiny-globe curve: a vertex shader bends the whole world (purely visual; physics stays flat).
  Strength is the `World Curve Radius` slider on the IsoCamera. It's applied automatically to
  every normal material at runtime, so the editor stays flat and easy to build in.

## Tile world
- The world is a grid of **1 m tiles**, each with a **height level** (0 to 3) and a
  **ground type** (grass, path, sand, water, ramp). One level is 1.25 m tall.
- **Cliffs** form wherever levels meet and can't be climbed or walked off.
  **Ramps** are the only way up and down.
- **Water sits below ground level**, carved into whatever level it's on. Rivers on high
  ground spill down waterfalls.
- The village is painted as two PNGs in `assets/maps/` (see the README there).
- **The wilds are procedural** (seeded): the lake pushes in from one side with a noise-shaped
  shoreline, and the forest closes in on the rest with a ragged edge and lone stragglers.
  Both avoid the village (paths, ramps, cliffs, buildings).
- **The lake can be waded into**, but it shelves away from a pebbly shore and darkens as it
  deepens. **Go too deep and you die** (why: TBD!). You slow down as the water rises.
- Trees between the camera and the player dither away so you never lose sight of yourself.
- The grid can be edited live from code and rebuilt,
  ready for terraforming, pond placement, etc.

## Code map

| File | Responsibility |
| --- | --- |
| `scenes/main.tscn` | Low-resolution world viewport and full-resolution UI |
| `scripts/player.gd` | Movement, wading, drowning and respawn |
| `scripts/iso_camera.gd` | Camera follow, rotation, pixel snap and shader globals |
| `scripts/pixel_display.gd` | Low-res display and subpixel compensation |
| `scripts/world_grid.gd` | Tile data, terrain meshes, collisions, water, trees and rebuild |
| `scripts/world_generator.gd` | Seeded lake and forest generation |
| `scripts/world_curve.gd` | Runtime curved material conversion |
| `shaders/world_curved.gdshader` | Visual deformation and occlusion fade |
| `scripts/conifer_mesh.gd` | Placeholder conifer mesh |
| `scripts/death_screen.gd` | Death UI and transitions |

Map authoring instructions: [assets/maps/README.md](../assets/maps/README.md).
