# It Game (working title)

A 3D game made in **Godot 4.8**.

- **Creative vision & art assets:** you
- **Code, scenes, systems, wiring things together:** Claude

![The starter greybox village](docs/first_run.png)

## Project documentation

- [Design](docs/DESIGN.md) — creative vision and unresolved design questions.
- [Milestones](docs/MILESTONES.md) — complete roadmap and shared task status.
- [Technical reference](docs/TECHNICAL.md) — architecture and implementation details.
- [Documentation workflow](docs/WORKFLOW.md) — how to update the shared tracker.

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

Full progress and other modules: [Milestones](docs/MILESTONES.md).

**Reshaping the village:** it's painted as two tiny PNGs in `assets/maps/`; the lake and
forest around it are generated from a seed. See [assets/maps/README.md](assets/maps/README.md).

---

## Getting it running (first time)

1. Download **Godot 4.8** (the standard version, not .NET) from <https://godotengine.org/download>.
   It's a single program, no installer needed.
2. Clone this repo (or download it as a ZIP from GitHub).
3. Open Godot → **Import** → pick the `project.godot` file in this folder.
4. Press **F5** (or the ▶ Play button, top right) to run the game.

### Controls (placeholder)

| Action          | Keyboard / Mouse  | Gamepad              |
|-----------------|-------------------|----------------------|
| Move            | WASD / Arrow keys | Left stick           |
| Sprint          | Shift             | X / Square*          |
| Rotate camera   | Q / E             | Left / Right bumper  |

Mind the lake: wade in too deep and you won't come back (well, you'll respawn).

\* Temporary binding, we'll pick real ones once we know what the game needs.

---

## Folder layout

```
assets/          <- YOUR stuff goes here
  maps/          The village, painted as pixel images (1 pixel = 1 tile)
  models/        3D models (.glb / .gltf preferred, .blend also works)
  textures/      Images used on models (.png)
  materials/     Godot material files (.tres) we make from your textures
  audio/music/   Music (.ogg preferred)
  audio/sfx/     Sound effects (.wav or .ogg)
  ui/            Menu art, icons, HUD pieces (.png)
  fonts/         .ttf / .otf
scenes/          Godot scenes (levels, characters, objects)
  main.tscn      The entry point: low-res pixel renderer + UI layer, wraps the level
scripts/         GDScript code
docs/            Notes, screenshots, design docs
```

## Bringing in art

### From Blockbench
1. Make your model as a **Generic Model** (File → New → Generic Model).
2. **File → Export → Export glTF Model**, choose **.glb**.
3. Drop the `.glb` into `assets/models/` (in your file browser or straight into Godot's FileSystem panel).
4. Tell Claude what it is ("this is a villager, a frog") and it'll get hooked up.

Blockbench tips for *this* game:
- **Blockbench units:** 16 Blockbench pixels = 1 block. Godot imports 1 block as 1 metre.
  The hooded player is about 1.1 m tall (~18 Blockbench pixels), and houses are about 4 m wide.
- **Set texture resolution on purpose.** The game renders chunky, so 16 to 32 texture pixels
  per metre matches the screen pixels nicely. Paint with a hard brush, no anti-aliasing.
- **Big flat things need extra cuts.** The tiny-globe curve bends models by moving their
  corners. One huge 2-triangle floor can't bend, so split large ground pieces into
  several smaller cubes or faces (about 1 to 2 m each). Small props and characters are fine as they are.
- Characters face **north (-Z)** in Blockbench, which is Godot's "forward".

### General

- **3D models:** export from Blender (or whatever you use) as **glTF Binary (`.glb`)**.
  It keeps meshes, materials, textures, skeletons and animations together in one file.
  Drop it in `assets/models/` and Godot imports it automatically.
- **Scale:** 1 unit = 1 metre. The current hooded placeholder character is about 1.1 m tall, for reference.
- **Pixel look tip:** because the game renders at 1/3 resolution, small details vanish.
  Favour bold shapes and flat-ish colour blocks over fine texture detail.
- **Facing direction:** characters should face **-Z** (Godot's "forward").
  In Blender that means facing **-Y** before export (or tick "+Y Up" in the exporter,
  which is the default).
- **Animations:** name them clearly (`idle`, `walk`, `run`, `pray`...) and Claude can hook them up.
- **Textures:** PNG, power-of-two sizes are nice but not required (512, 1024, 2048).
- **Commit the `.import` files** Godot creates next to your assets; they hold import settings.
  The `.godot/` folder is a cache and is ignored on purpose.

## Workflow

1. You describe what you want (a mechanic, a vibe, a level, a reference game, a sketch...).
2. Claude builds it on a branch and pushes it.
3. You pull it, press F5, play it, and say what feels wrong or right.
4. Update the shared milestone tracker when acceptance criteria are met; sync it before committing.
5. Repeat.
