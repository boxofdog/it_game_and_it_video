# Documentation workflow

**Keep docs short.** Record only decisions, interfaces, constraints, next actions and essential instructions. Prefer one-line bullets; link instead of repeating. Edit existing sections rather than appending. Delete obsolete material. Aim for under 100 lines per human-facing document (roadmap and essential reference tables excepted); split by topic only when necessary. Do not create routine session reports or duplicate checklists.

## Update status

Edit a checkbox in [README](../README.md) or [MILESTONES](MILESTONES.md), using the file editor. Keep its ID and hidden marker. Then run from the repo root:

```sh
python3 docs/tools/sync_milestones.py
python3 docs/tools/sync_milestones.py --check
```

Alternatively, set a task by ID: `python3 docs/tools/sync_milestones.py --set SLICE-01 done` (or `open`). Windows: use `py -3` if needed.

- [milestones.json](milestones.json) owns IDs, labels, grouping and synchronized status. Edit existing status via checkboxes or `--set`, not JSON. Add new tasks in JSON; never reuse IDs. Migrate all views before removing IDs.
- Sync propagates edits and counts across both views, preserving surrounding prose. Deleting a checkbox is not a status update.
- GitHub Actions syncs after pushes on each branch if allowed to write. Pull bot commits before editing; resolve merge conflicts first. If automation fails, sync locally and commit. Separate unmerged branches do not sync live.

## Definition of done

Verify the criterion in code or a reproducible test; note evidence in the commit/PR. Explicit playtest tasks require a real playtest. Reopen regressions. Initial BASE status is source-reviewed through 7400e17, not independently playtested. Future modules are proposed and can overlap.

## Ownership

[DESIGN](DESIGN.md) owns creative decisions; [TECHNICAL](TECHNICAL.md) owns architecture; [MILESTONES](MILESTONES.md) owns the human-readable roadmap. Update only affected docs alongside code. Preserve open questions, distinguish proposals, and leave authored flavor text to the owner.
