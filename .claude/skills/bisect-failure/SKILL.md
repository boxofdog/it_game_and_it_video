---
name: bisect-failure
description: Find which change caused a test failure or regression before touching
  anything, especially when other contributors push to the same branch.
  Use when the owner says bisect, or whenever a failure appears after
  merging someone else's work.
---

## Procedure

1. Record the exact failing check and its measured value.
2. Rerun once to rule out a flake.
3. Check out the other side's latest commit alone in a separate worktree (`git worktree add --detach <dir> <commit>`), import, and run only the failing suite.
4. Same failure there: it is theirs. Report it with the number and leave their work alone.
5. Passes there: it is yours. Narrow it down within your change and fix it.
6. Remove the worktree.

## Project conventions

- Other agents push to `main`; pull first and never rewrite their commits.

## Tools

- `git worktree`
- [tools/run_tests.sh](../../../tools/run_tests.sh)
