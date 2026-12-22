<!-- mirror:agent-workflow -->
<a id="shared-agent-workflow"></a>

> Read and follow `docs/WORKFLOW.md` before working in this repository.
>
> **Start here (understand the repo before searching):**
> - **Docs:** `docs/DESIGN.md` (feel & proposals), `docs/TECHNICAL.md` (system-to-file index), `docs/FEATURES.md` (status & prerequisites), `docs/MILESTONES.md` (playable checks), `docs/DEV_IDEAS.md` (parked ideas), `docs/SKILLS.md` (owner shorthand routines).
> - **Skills:** `.claude/skills/` is canonical, symlinked to `.agents/skills/` for Codex and Gemini/Antigravity.
> - **Repository layout:**
>   - `project.godot` — Godot 4.8 Forward+ config, Input Map, autoloads (`WorldCurve`, `GameState`), `config/version`.
>   - `scenes/` — `main.tscn` (entry), `levels/` (`test_range.tscn`), `camera/`, `player/`, `characters/`, `interiors/`, `items/`, `props/`.
>   - `scripts/` — core (`pixel_display.gd`, `iso_camera.gd`, `world_curve.gd`, `world_grid.gd`, `world_generator.gd`, `world_objects.gd`, `conifer_mesh.gd`, `debug_menu.gd`, `death_screen.gd`, `input_mode.gd`) plus `characters/`, `dialogue/`, `interiors/`, `items/`, `lighting/`, `placement/`, `props/`, `save/`, `ui/`, `villagers/`.
>   - `shaders/` — globe curve & toon lighting (`world_curved*.gdshader*`), outlines (`screen_outline`, `world_outline`, `outline_mask`), void ink/smoke, mist, placement ghost.
>   - `data/` — `dialogue/`, `lighting/` (`day_cycle.tres` + time presets), `villagers/` (catalog & schemas); each has an authoring `README.md`.
>   - `assets/` — `models/` (character/villager templates, `villager_skull.blend`), `maps/`, `ui/`, `audio/`, `fonts/`, `materials/`, `textures/`.
>   - `tests/` — headless Godot suites run with `tools/run_tests.sh`.
>   - `tools/` — `run_tests.sh`, `sync_docs.py`, `check_docs.py`, `animation_audit.gd`, `blender/` (rig/clip generator), `capture/` (capture scripts + `encode.sh`).
> - **Core rules:** Pull latest `main` first; keep creative calls and flavor text with the owner; run `tools/run_tests.sh` and `python3 tools/sync_docs.py && python3 tools/check_docs.py`; bump the last number of `config/version` in `project.godot` on every push.
> - **Agent scope:** ChatGPT Codex (`AGENTS.md`), Claude Opus (`CLAUDE.md`) and Gemini Neon (`GEMINI.md`) share this workflow, except **only Gemini is prohibited from creating, editing, tuning or regenerating animations, procedural motion layers, face keys or Blender rigs** (see `GEMINI.md`).

<!-- links -->
[Source · docs/WORKFLOW.md](docs/WORKFLOW.md#shared-agent-workflow) · [AGENTS.md](AGENTS.md#shared-agent-workflow) · [CLAUDE.md](CLAUDE.md#shared-agent-workflow) · [GEMINI.md](GEMINI.md#shared-agent-workflow)
<!-- /shared -->
