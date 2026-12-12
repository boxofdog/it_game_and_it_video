# It Game (working title)

A 3D Godot game. See [design](docs/DESIGN.md) for the pitch.

**Docs:** [Design](docs/DESIGN.md) · [Roadmap](docs/MILESTONES.md) · [Technical](docs/TECHNICAL.md) · [Workflow](docs/WORKFLOW.md)

**Next:** [First complete gameplay loop](docs/MILESTONES.md#slice--first-complete-gameplay-loop).

## Run

Download the version specified in [project.godot](project.godot) from [Godot](https://godotengine.org/download) (standard, not .NET), clone the repo, import `project.godot`, press F5.

Controls: [Godot input settings](project.godot#L23) and the in-game hint.

## Create assets

- [Paint the village maps](assets/maps/README.md).
- Blockbench: Generic Model → export glTF Binary (.glb) → `assets/models/`. Blender: export .glb; face -Y with +Y Up.
- Scale: 1 block / 16 Blockbench pixels = 1 m in Godot. Player ~1.1 m; houses ~4 m wide. Face -Z in Godot/Blockbench.
- Use hard-edged textures (~16–32 pixels/m); prioritize bold shapes. Subdivide large flat surfaces every 1–2 m for world curvature.
- Name animations clearly (`idle`, `walk`, `run`, `pray`). Put PNGs in `assets/textures/`, music (.ogg) and SFX (.wav/.ogg) in `assets/audio/`, UI and fonts in their respective asset folders.
- Commit asset `.import` settings, not the `.godot/` cache.

See [workflow](docs/WORKFLOW.md) for contribution rules.
