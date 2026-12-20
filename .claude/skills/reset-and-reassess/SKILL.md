---
name: reset-and-reassess
description: Stop chasing a failing approach or sunk-cost rabbit hole, step back to the owner's actual request, and switch to the simplest working direction. Use when the owner says reset and reassess, step back, or sanity check, or after several failed attempts start snowballing into side-effect fixes.
---

## Procedure

1. Stop editing immediately. Do not try one more workaround or layer another fix onto the current approach.
2. Re-read the owner's actual request word for word. Compare what was asked for against everything currently being built, rewritten or debugged.
3. Inspect the current footprint (`git status --short`, `git diff --stat`). Separate what directly serves the request from speculative rewrites, added machinery and problems caused by your own changes.
4. If a real bug surfaced, verify it with the smallest standalone test before redesigning any system around a guess.
5. Choose the simplest clean path forward. Discard sunk-cost edits that do not earn their keep.
6. If the simpler path changes scope or needs a creative call, pause and lay out the options in plain English before writing more code.

## Project conventions

- Follow the [workflow](../../../docs/WORKFLOW.md). Keep reports brief and in plain English.
- [durable-fix](../durable-fix/SKILL.md) means avoiding brittle hacks, not building elaborate machinery where a simple primitive works better.
- When resetting, tell the owner plainly what you dropped, what the real problem was, and the simpler plan.

## Tools

- `git status --short`, `git diff --stat`, `git checkout -- <file>`
