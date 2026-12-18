---
name: simplify
description: Review and simplify changed code for reuse, clarity and efficiency while preserving behavior. Use when the owner says simplify or asks to clean up a change.
---

## Procedure

1. Review the requested files or change. With no scope given, inspect the working diff and new files, or the latest commit if the tree is clean.
2. Look for duplicated logic, unnecessary state, tangled branches and repeated work. Check whether an existing helper already covers the case.
3. Apply the smallest useful cleanup. Preserve unrelated edits, public interfaces, save compatibility and gameplay timing. Leave clear code alone.
4. Run the affected checks with [test-suite](../test-suite/SKILL.md). Report what changed and what you verified.

## Project conventions

- Follow the [workflow](../../../docs/WORKFLOW.md). Keep each rule in one place.
- For hot paths, check per-frame allocations and repeated scene searches. Measure before claiming a speedup.

## Tools

- `git diff HEAD`, `git status --short`, `git show HEAD`, `rg`
