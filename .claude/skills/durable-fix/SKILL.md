---
name: durable-fix
description: Fix the cause of a problem in a way that survives the owner changing the
  art (reshaping, retexturing, re-decimating) instead of tuning to
  today's pixels, vertices or textures. Use when the owner says durable
  fix, and by default for every visual fix.
---

## Procedure

1. Reproduce the problem and find its cause, not just where it shows.
2. Ask what the fix assumes: specific vertex counts, pixel positions, texture layouts, magic offsets. Remove each assumption.
3. Derive what the fix needs from the data itself (measured outlines, bounds, the camera, the rig).
4. Check it against a deliberately different case (another head, another resolution) if one exists.
5. Lock it in with the measure-it skill.

## Project conventions

- The owner's standing rule: no fixes tied to particular pixels or geometry ([workflow](../../../docs/WORKFLOW.md)).

## Tools

- The measure-it and live-check skills
