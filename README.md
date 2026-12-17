# It Game (working title)

A 3D Godot game. See [design](docs/DESIGN.md) for the pitch.

**Docs:** [Design](docs/DESIGN.md) · [Roadmap](docs/MILESTONES.md) · [Features](docs/FEATURES.md) · [Dev ideas](docs/DEV_IDEAS.md) · [Technical](docs/TECHNICAL.md) · [Workflow](docs/WORKFLOW.md)

**Next:** [Technical character foundation](docs/MILESTONES.md#m01-technical-character-foundation).

## Run

Download the version specified in [project.godot](project.godot) from [Godot](https://godotengine.org/download) (standard, not .NET), clone the repo, import `project.godot`, press F5.

Controls: [Godot input settings](project.godot#L23) and the in-game hint.

Tests: `godot --headless --path . -s res://tests/<test>.gd` for each file in [tests](tests). Dialogue coverage: [data/dialogue](data/dialogue/README.md).

## Create assets

- [Paint the village maps](assets/maps/README.md).
- Characters: [Blender model, rig and export conventions](assets/models/README.md).
- Props: export glTF Binary (.glb) → `assets/models/`; face -Y with +Y Up. Blockbench is optional.
- Scale: 1 Blender unit = 1 m in Godot (optional Blockbench: 16 pixels = 1 m). Player ~1.1 m; houses ~4 m wide. Face -Z in Godot/Blockbench.
- Use hard-edged textures (~16–32 pixels/m); prioritize bold shapes. Subdivide large flat surfaces every 1–2 m for world curvature.
- Put PNGs in `assets/textures/`, music (.ogg) and SFX (.wav/.ogg) in `assets/audio/`, UI and fonts in their respective asset folders.
- Commit asset `.import` settings, not the `.godot/` cache.

See [workflow](docs/WORKFLOW.md) for contribution rules.
