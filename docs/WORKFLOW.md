# Shared project workflow

All contributors and agents follow this file. Keep agent entry points as links here.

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

- Link to the owner of a fact. Avoid copying checklists, tuning values, method lists or instructions.
- Edit in place. When an idea advances, move the agreed part and keep only unresolved details in Dev Ideas.
- Keep docs and replies brief. Prefer one point per bullet. Aim for fewer than 100 lines per document except essential references.
- Remove stale text. Skip session logs and release histories. Record verification evidence in the commit or PR.

## Verify and ship

- Run relevant tests and playtest integration changes. Extend save tests when state changes. Mark only verified criteria complete. Explicit playtests require actual play. Reopen regressions.
- For owner captures, use the game camera at the [configured viewport size](../project.godot). Disable cursor look unless demonstrating it.
- Run `python3 tools/check_docs.py` after doc changes. Review the diff for repeated facts and conflicting instructions the check cannot detect.
- Commit affected docs with the work. Increment the last component of `config/version` in [project settings](../project.godot) for every push. Larger bumps are the owner's call.
- Push to `main`. Use another branch only at the owner's request or when required by the environment. Merge required branches before finishing.
- Tell the owner which version shipped, what changed and what remains unverified.
