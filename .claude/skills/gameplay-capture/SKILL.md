---
name: gameplay-capture
description: Record gameplay demonstrations, animation previews, before-and-after
  comparisons, contact sheets and multi-beat story clips for the owner
  to review. Use when the owner says capture, GIF, contact sheet,
  compare, story or asks to see something in motion.
---

## Procedure

1. Name what the clip must show and the beats in order.
2. Copy [capture_faces.gd](../../../tools/capture/capture_faces.gd) to a new `tools/capture/capture_<thing>.gd` (or reuse one) and write its `run()`.
3. Set up the scene with deterministic starting conditions: teleport or place characters, face them to the camera if their faces matter, then `settle()`.
4. Drive the action through the game's own systems (debug menu calls, inputs, `play_action`), never by posing nodes by hand.
5. `shoot()` the frames; `crop_around()` the subject.
6. Encode with [encode.sh](../../../tools/capture/encode.sh): `gif`, `sheet`, `compare` or `video` (long or busy clips).
7. Look at the result before sending it (a few key frames, not a big sheet; see [what to send](../../../docs/WORKFLOW.md)), and say plainly if it shows a problem.

## Project conventions

- Through the game camera at the configured viewport size, cursor look off unless the clip is about it ([workflow](../../../docs/WORKFLOW.md#verify-and-ship)). The base handles this.
- Frames are the game's own pixels; scale up only by whole steps (encode does).
- Run one Godot process at a time.

## Tools

- [tools/capture/capture_base.gd](../../../tools/capture/capture_base.gd): setup, `shoot`, `settle`, `face_camera`, `still_villager`, `crop_around`
- [tools/capture/capture_faces.gd](../../../tools/capture/capture_faces.gd): worked example and template
- [tools/capture/capture_pivot.gd](../../../tools/capture/capture_pivot.gd): sprint turnaround (skid, pivot, scramble) per case, with per-frame peg drift, skin depth, head lead and bone pops for animation-audit
- [tools/capture/encode.sh](../../../tools/capture/encode.sh): GIF, contact sheet, side-by-side, MP4
- Older single-purpose captures: `tools/capture_*.gd`
