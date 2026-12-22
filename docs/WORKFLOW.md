# Shared project workflow

<!-- source:agent-workflow -->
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
[Source · docs/WORKFLOW.md](WORKFLOW.md#shared-agent-workflow) · [AGENTS.md](../AGENTS.md#shared-agent-workflow) · [CLAUDE.md](../CLAUDE.md#shared-agent-workflow) · [GEMINI.md](../GEMINI.md#shared-agent-workflow)
<!-- /shared -->

## Before work

- Pull the latest `main`. Describe the change, read the design, milestones, feature dependencies and relevant sources below.
- The owner approves creative decisions and writes flavor text. Keep proposals labeled and preserve unresolved questions.
- Independent features may proceed in parallel. Check for concurrent edits before pushing.

## One home for each fact

| When changing | Edit here |
|---|---|
| Player experience and design decisions | [Design](DESIGN.md) |
| Unscheduled ideas, examples and open questions | [Dev Ideas](DEV_IDEAS.md) |
| Implementation status, stable IDs and direct prerequisites | [Features](FEATURES.md) |
| Playable outcomes and integration checks | [Milestones](MILESTONES.md) |
| Behavior, settings and bindings | Source files via the [technical index](TECHNICAL.md) |
| How to author an asset or data file | The nearest authoring README, linked from the index |
| Game launch and test commands | [Project README](../README.md#run) |
| Shorthand terms the owner invokes | [Skills](SKILLS.md) |

- Prefer links. For wording needed in several places, use a shared block. Keep checklists and settings in their owning file.
- Edit in place. When an idea advances, move the agreed part and keep only unresolved details in Dev Ideas.
- Keep docs and replies brief. Prefer one point per bullet. Aim for fewer than 100 lines per document except essential references.
- Remove stale text. Skip session logs and release histories. Record verification evidence in the commit or PR.

## Shared passages

Edit only the quoted text in the **Source** file. On pushes to main, [GitHub](../.github/workflows/shared-docs.yml) refreshes copies and reciprocal links. A generated refresh belongs to the originating version.

- To share a passage, bracket a Markdown quote or list with `<!-- source:name -->` and `<!-- /shared -->` on separate lines.
- At each destination, use `<!-- mirror:name -->` and the same closing marker. Use a unique lowercase slug. Keep relative links outside shared text.
- For local sync before commits, enable the [hook](../.githooks/pre-commit) with `git config --local core.hooksPath .githooks` if no custom hooks are installed. Partial edits defer to GitHub.
- To preview staged Markdown, run `python3 tools/sync_docs.py`. The next sync replaces edits inside mirrors.

## Verify and ship

- Run relevant tests and playtest integration changes. Extend save tests when state changes. Mark only verified criteria complete. Explicit playtests require actual play. Reopen regressions.
- For owner captures, use the game camera at the [configured viewport size](../project.godot). Disable cursor look unless demonstrating it.
- Show motion as a GIF or video, and a pose as one head-on, fully in frame still. Avoid many-frame contact sheets: they show the owner less and cost tokens.
- GIFs play at real speed, never slow motion. Encode them with [encode.sh](../tools/capture/encode.sh), which keeps every frame's delay viewers honour.
- Run `python3 tools/check_docs.py` after syncing. Review the diff for repeated facts and conflicting instructions the check cannot detect.
- Commit affected docs with the work. Increment the last component of `config/version` in [project settings](../project.godot) for every push. Larger bumps are the owner's call.
- Push to `main`. Use another branch only at the owner's request or when required by the environment. Merge required branches before finishing.
- Tell the owner which version shipped, what changed and what remains unverified.
