# It Game (working title)

A 3D Godot 4.8 game. Creative vision and art: owner. Implementation: Claude.

![Starter greybox village](docs/first_run.png)

**Docs:** [Design](docs/DESIGN.md) · [Roadmap](docs/MILESTONES.md) · [Technical](docs/TECHNICAL.md) · [Workflow](docs/WORKFLOW.md)

## Next proposed milestone

<!-- milestones:start -->
**Progress: 0/7 tasks implemented.**

Toggle a checkbox here or in another milestone view; sync propagates the change.

### SLICE — First complete gameplay loop (0/7)

Proposed next milestone: one villager, one patron, one meaningful debt cycle. Placeholder art is fine.

- [ ] `SLICE-01` Interact with a placeholder villager <!-- milestone:SLICE-01 -->
- [ ] `SLICE-02` Display dialogue and allow a player response <!-- milestone:SLICE-02 -->
- [ ] `SLICE-03` Recruit a villager and persist membership for the session <!-- milestone:SLICE-03 -->
- [ ] `SLICE-04` Place the Abyssal One's pond and receive patron dialogue <!-- milestone:SLICE-04 -->
- [ ] `SLICE-05` A recruited villager produces prayers; player can collect or credit them <!-- milestone:SLICE-05 -->
- [ ] `SLICE-06` Track a prayer quota, submit payment and show the patron's response <!-- milestone:SLICE-06 -->
- [ ] `SLICE-07` Playtest the complete talk → recruit → pray → repay loop <!-- milestone:SLICE-07 -->
<!-- milestones:end -->

## Run

Download [Godot 4.8](https://godotengine.org/download) (standard, not .NET), clone the repo, import `project.godot`, press F5.

| Action | Keyboard | Gamepad |
| --- | --- | --- |
| Move | WASD / arrows | Left stick |
| Sprint | Shift | X / Square (temporary) |
| Camera rotation | Q / E | Bumpers |

## Create assets

- [Paint the village maps](assets/maps/README.md); lake and forest are seeded.
- Blockbench: Generic Model → export glTF Binary (.glb) → `assets/models/`. Blender: export .glb; face -Y with +Y Up.
- Scale: 1 block / 16 Blockbench pixels = 1 m in Godot. Player ~1.1 m; houses ~4 m wide. Face -Z in Godot/Blockbench.
- Use hard-edged textures (~16–32 pixels/m); prioritize bold shapes. Subdivide large flat surfaces every 1–2 m for world curvature.
- Name animations clearly (`idle`, `walk`, `run`, `pray`). Put PNGs in `assets/textures/`, music (.ogg) and SFX (.wav/.ogg) in `assets/audio/`, UI and fonts in their respective asset folders.
- Commit asset `.import` settings, not the `.godot/` cache.

Describe changes → Claude implements → pull and playtest → update [milestones](docs/MILESTONES.md).
