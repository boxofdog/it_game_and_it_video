# Lighting presets

Each `.tres` here is a [LightingPreset](../../scripts/lighting/lighting_preset.gd): one look for the outdoors, put on the level by the [LightingRig](../../scripts/lighting/lighting_rig.gd).

- Copy a preset, change `title`, `notes` and the values, and it appears in the debug menu's World tab.
- The ambient colour is the colour of the shade; the sun lifts lit faces into the brighter toon bands.
- Keep `sun_elevation` clear of about 33° and 7°: flat ground sits on a band edge there and its facets speckle.
- `mist` (0..1 of the ground), `mist_color`, `mist_opacity` and `mist_height` set the [ground mist](../../scripts/lighting/ground_mist.gd); `haze` is volumetric fog in the air.
- Haze needs Forward+, and the true look does too. Capture with `tools/capture/capture_lighting.gd` and `--rendering-driver vulkan` (in a container, install `mesa-vulkan-drivers` first).
