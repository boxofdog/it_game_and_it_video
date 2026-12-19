# Lighting presets

Each `.tres` here is a [LightingPreset](../../scripts/lighting/lighting_preset.gd): the outdoor light at one moment, put on the level by the [LightingRig](../../scripts/lighting/lighting_rig.gd). The four here are reference looks (morning, noon, golden hour, night), proposals for the owner.

- Copy a preset, change `title`, `notes` and the values, and it appears in the debug menu's World tab.
- Light the scene; don't grade it. The level's environment holds the tonemapper (Linear) with no adjustments, so colours come out as painted wherever the light is white.
- Fully lit, a face gets `sun_energy` plus the ambient; keep that near 1 at noon so the art reads true, and the sun at least twice the ambient (the test checks it).
- The ambient colour is the shade and shadow colour: keep it cool (blue, violet, slate) against a warm or white sun.
- `sun_heading` is the compass direction the light comes from: 0 south (+Z), 90 east (+X), -90 west. Morning sun from the east, noon from the south, evening from the west; at night it is the moon.
- Any `sun_elevation` works: level ground lights as one plane, so a low sun gives long shadows without speckling.
- Every soft edge (cast shadows, toon band edges, cloud edges, lamp falloff) dithers in pixels in the [toon light](../../shaders/world_curved_body.gdshaderinc); characters are lit by their smooth normals, the world flat per triangle.
- `clouds` (0..1) is the share of the ground under drifting cloud shadow; the sun lands only in the gaps.
- `practicals` (0..1) lights the lamps ([PracticalLight](../../scripts/lighting/practical_light.gd), e.g. the [lantern](../../scenes/props/lantern.tscn)).
- `mist` (0..1 of the ground), `mist_color`, `mist_opacity` and `mist_height` set the [ground mist](../../scripts/lighting/ground_mist.gd); `haze` is volumetric fog in the air. Keep fog and haze light.
- Haze needs Forward+, and the true look does too. Capture with `tools/capture/capture_lighting.gd` and `--rendering-driver vulkan` (in a container, install `mesa-vulkan-drivers` first).
