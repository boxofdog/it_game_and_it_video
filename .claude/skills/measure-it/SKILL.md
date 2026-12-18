---
name: measure-it
description: Turn a visual quality into an automated check that measures it the way
  the player sees it (screen pixels at the game's resolution, game
  units, timings), so a later reshape or retexture can't quietly break
  it. Use when the owner says measure it, or after fixing anything that
  was judged by eye.
---

## Procedure

1. State the quality as a number: "the smile arch is at least two screen pixels thick", "the stomp never sinks below the floor".
2. Measure from the real data (meshes, animation tracks, the camera), not from constants that copy today's art.
3. Convert to what the player sees: screen pixels via the camera and the picture's rows, seconds via the game clock.
4. Pick thresholds with headroom over today's value, and print the measured value in the check's label.
5. Make the check fail on the old, broken version first, then pass on the fix.
6. Add it to the suite that owns the area.

## Project conventions

- [test_face_keys](../../../tests/test_face_keys.gd) is the pattern: triangles projected through the game camera, measured in screen pixels.

## Tools

- [tests](../../../tests)
- [tools/run_tests.sh](../../../tools/run_tests.sh)
