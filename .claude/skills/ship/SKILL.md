---
name: ship
description: Publish finished work: pull, check docs, bump the version, commit with
  evidence, push and report. Use when the owner says ship, and at the
  end of every verified change.
---

## Procedure

1. Pull `main` (rebase). Resolve conflicts: text by merging both sides; generated models by regenerating from the merged script; versions by taking the next free number.
2. Run the test-suite skill (full suite for code or model changes).
3. Update the docs that own the changed facts ([one home for each fact](../../../docs/WORKFLOW.md#one-home-for-each-fact)), then `python3 tools/sync_docs.py` and `python3 tools/check_docs.py`.
4. Increment the last number of `config/version` in [project.godot](../../../project.godot).
5. Commit with what changed and the evidence (test counts, measured values, what was captured); end with the attribution lines your harness requires.
6. Push to `main`, retrying on network errors.
7. Tell the owner the version, what changed and what is unverified.

## Project conventions

- [Workflow: verify and ship](../../../docs/WORKFLOW.md#verify-and-ship)

## Tools

- [tools/check_docs.py](../../../tools/check_docs.py), [tools/sync_docs.py](../../../tools/sync_docs.py)
- [tools/run_tests.sh](../../../tools/run_tests.sh)
