# Workflow

- **Commit and push all project work to `main`.** Pull latest first; do not create separate working branches unless the owner requests one. If the environment requires a separate branch, merge into `main` before considering work complete.
- **One source, links elsewhere.** Design decisions: [DESIGN](DESIGN.md); implementation and dependencies: [FEATURES](FEATURES.md), integration and playtests: [MILESTONES](MILESTONES.md); unscheduled ideas/questions: [DEV_IDEAS](DEV_IDEAS.md); implementation/settings: [source index](TECHNICAL.md). Never duplicate checklists, values or instructions.
- Keep prose and replies brief; prefer one-line bullets. Update in place, delete stale material, and avoid routine session reports. Aim for under 100 lines per human-facing doc except essential references.
- Owner approves creative decisions and writes flavor text. Preserve open questions; proposals are not approvals.
- Before work, read the design, roadmap and relevant sources. After work, update only affected docs in the same commit.
- Update each status in its owning document. Keep stable IDs and list direct prerequisites in FEATURES. Check only criteria verified in code or reproducible tests; record evidence in commit/PR. Reopen regressions. Explicit playtest tasks require a real playtest.
- Initial BASE implementation status is source-reviewed through 7400e17, not independently playtested.
- **Version every push.** Bump `config/version` in [project settings](../project.godot) (the last number for each pushed change; bigger steps are the owner's call) and tell the owner the version pushed. The debug menu shows it with the build commit.
- **Captures for the owner** (GIFs, contact sheets): through the game camera at the game's own 1920×1080 (smaller windows render fewer, bigger pixels), with the Imp's cursor look off (debug menu) unless the clip is about cursor tracking.
- Describe change → implement → pull and playtest → update milestone. Modules can overlap.
