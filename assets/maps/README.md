# Painting terrain

Open the [test range](../../scenes/levels/test_range.tscn) and select **WorldGrid**. Paint its [height](test_range_height.png) and [ground](test_range_ground.png) PNGs at equal dimensions. One pixel represents one metre-square tile. North is up.

## Painting

- Use a hard pencil without antialiasing. Godot picks the nearest legend color. Get exact RGB values from [WorldGrid](../../scripts/world_grid.gd).
- Height uses `HEIGHT_LEGEND`. Adjacent levels form cliffs. Connect neighboring levels with a continuous ramp or stair strip. Widen it with parallel strips.
- The grid infers uphill direction. An invalid strip becomes a flat path and logs a warning. Stairs have stepped visuals over smooth collision.
- Ground uses `GROUND_LEGEND`. Transparent means grass. Painted water cuts into the level and blocks walking. A drop between water levels makes a waterfall.
- Lakes shelve toward deeper water. Forest blocks traversal. Both extend beyond the map edge.
- Resize both canvases together without resampling. Recheck prop positions, spawn points and reserved footprints afterward.

## Generation and saves

- The test range paints its lake and forest. Enable procedural wilds in the Inspector for generated maps. Use a fixed seed for repeatability or reroll to preview alternatives.
- Protect scenery from [generation](../../scripts/world_generator.gd) with the `keep_clear` group and optional `keep_clear_radius` metadata. Reserve fixed footprints separately with `reserved_tiles` for placement.
- Inspect changes in the editor or a fresh world. Existing [saves](../../scripts/save/world_snapshot.gd) restore stored terrain. A changed map path or size can prevent restoration.
- Use **Show Tile Checker** to inspect alignment. Keep tall trees away from important camera sightlines.
