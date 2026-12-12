# Documentation workflow

The repository is the shared record for the owner, Claude and other coding assistants.

| File | Authority |
| --- | --- |
| [DESIGN.md](DESIGN.md) | Creative vision, constraints, decisions and open questions |
| [milestones.json](milestones.json) | Canonical task IDs, labels, grouping and last synchronized status |
| [MILESTONES.md](MILESTONES.md) | Complete human-editable milestone view |
| [TECHNICAL.md](TECHNICAL.md) | Technical implementation reference |
| [README.md](../README.md) | Project entry point, setup and next milestone view |

## Updating progress

Edit a checkbox in any of the three tracked Markdown views: README, DESIGN or MILESTONES. Use GitHub's file editor or your local editor; repository Markdown checkboxes are not necessarily clickable in rendered file view. Change only the box, not its ID or hidden comment.

From the repository root, run:

```sh
python3 docs/tools/sync_milestones.py
python3 docs/tools/sync_milestones.py --check
```

On Windows, use `py -3` instead of `python3` if needed. Or update directly by stable ID (works for reopening too):

```sh
python3 docs/tools/sync_milestones.py --set SLICE-01 done
python3 docs/tools/sync_milestones.py --set SLICE-01 open
```

The sync tool compares checkbox edits to the canonical last synchronized state, reconciles changes, and regenerates all views and counts. Unchanged copies do not override the edit. It preserves text outside generated blocks. Do not directly edit the registry's `done` fields for existing tasks; use checkboxes or `--set`. Changes to titles, labels, new tasks and grouping belong in the registry. Use unique stable IDs; do not reuse IDs or delete existing ones without deliberately migrating all views. Mark new tasks open unless implementation evidence exists. Deleting a checkbox is not a status update.

The GitHub Actions workflow (when enabled with write permission) runs on pushes affecting the tracker and commits the synchronized copies back to the same branch. No live updates across separate unmerged branches; synchronize before committing and resolve merge conflicts before running the sync. If the bot cannot push (permissions or branch protection), use the local commands and commit the resulting files yourself. Pull the bot's commit before further edits.

## Definition of done

A checkbox means the named acceptance criterion is implemented at its stated scope, not that the whole game is polished. Verify against code or a reproducible test; record a test result or implementation reference in the relevant commit/PR. If a task explicitly calls for playtesting, do not check it without actually running it. Reopen regressions. The initial BASE status is based on the code and commits through 7400e17, not an independent runtime test.

Module order and future task breakdown are proposed, not binding creative decisions. Modules can overlap and may be worked independently when dependencies allow. The first playable loop is the suggested next target; testing and persistence may start alongside it.

## Agent responsibilities

Read DESIGN, MILESTONES, and the relevant technical notes before work. Preserve undecided questions and distinguish proposals from owner-approved decisions. Update design when an owner-approved decision changes, technical documentation when architecture changes, and shared task status only for completed criteria. Do not create separate status checklists or silently expand game scope. Commit implementation and synchronized documentation together when possible. Never mark a task complete merely because it was requested or generated. Do not alter creative prose unless asked.
