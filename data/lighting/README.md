# Lighting presets

Each `.tres` here is a [LightingPreset](../../scripts/lighting/lighting_preset.gd): the outdoor light at one moment of the day, put on the level by the [LightingRig](../../scripts/lighting/lighting_rig.gd). The looks are proposals for the owner.

- [day_cycle.tres](day_cycle.tres) pins each preset to a clock time (`"HH:MM"`); the rig blends between neighbouring keys by the world clock, every 10 seconds of clock time, wrapping past midnight. To add a key, copy a preset, change `title`, `notes` and the values, and add it to the cycle.
- The debug menu's World tab has a button per key, which sets the clock there, and "Day in a minute" to run the clock fast; the light follows either way.
- Light the scene; don't grade it. The level's environment holds the tonemapper (Linear) with no adjustments, so colours come out as painted wherever the light is white.
- Fully lit, a face gets `sun_energy` plus the ambient; keep that near 1 at noon so the art reads true, and the sun at least twice the ambient (the test checks it).
- The ambient colour is the shade and shadow colour: keep it cool (blue, violet, slate) against a warm or white sun.
- `sun_heading` is the compass direction the light comes from: 0 south (+Z), 90 east (+X), -90 west. Morning sun from the east, noon from the south, evening from the west; at night it is the moon.
- Any `sun_elevation` works: level ground lights as one plane, so a low sun gives long shadows without speckling.
- The [toon light](../../shaders/world_curved_body.gdshaderinc) blends between bands across a whole flat face as the sun moves. Curved characters alternate full shades across wider bands. Shadows, cloud edges and lamp falloff use softer dithering.
- `clouds` (0..1) is the share of the ground under drifting cloud shadow; the sun lands only in the gaps. Under cloud the light is sky light from overhead in `cloud_color` (blue at dawn, near white by late morning), with object shadows almost gone; 1 is a full blanket, where the ambient is the main light (the key-over-fill rule then doesn't apply).
- `dew` (0..1) darkens patches of grass and, more faintly, the forest floor. The wet surface reflects the sky and catches direct light as the viewing angle changes.
- `practicals` (0..1) lights the lamps ([PracticalLight](../../scripts/lighting/practical_light.gd), e.g. the [lantern](../../scenes/props/lantern.tscn)).
- `night` (0..1) is how much it's night: 1 from 21:00 to 5:00. The Imp's eyes glow by it.
- `mist` (0..1 of the ground), `mist_color`, `mist_opacity` and `mist_height` set the [ground mist](../../scripts/lighting/ground_mist.gd); `haze` is volumetric fog in the air. Keep fog and haze light; a closer, pale blue fog makes a dawn's distance haze.
- Haze needs Forward+, and the true look does too. Capture keys with `tools/capture/capture_lighting.gd`, a whole day with `tools/capture/capture_day.gd` (encode it as `video`), both with `--rendering-driver vulkan` (in a container, install `mesa-vulkan-drivers` first).
