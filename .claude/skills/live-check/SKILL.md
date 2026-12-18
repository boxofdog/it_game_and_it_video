---
name: live-check
description: Check what a real screen shows at a given resolution: that the low-
  resolution game picture lands as even, square pixel blocks and the UI
  scales. Use after changing rendering, pixel scale, UI layout or window
  settings, or when the owner asks how it looks at a resolution.
---

## Procedure

1. Pick the resolutions that matter (the owner's 1440p, plus 1080p and an odd one such as 2560x1600).
2. Run [live_check.sh](../../../tools/capture/live_check.sh) for each: it renders on a virtual screen, grabs the real screen and counts pixel runs.
3. Every run must be a whole multiple of the pixel size. Any uneven run is a failure; find where (`pixel_runs.py` samples the 3D area) before blaming the renderer.
4. Look at the grab for UI size and sharpness.
5. Report the pixel size, the picture size and the run tally.

## Project conventions

- Screen scaling rules live in [pixel_display.gd](../../../scripts/pixel_display.gd); [test_pixel_scale](../../../tests/test_pixel_scale.gd) covers the maths headlessly.
- This environment has no GPU, so frame rate is never verified here: say so.

## Tools

- [tools/capture/live_check.sh](../../../tools/capture/live_check.sh)
- [tools/capture/screen_grab.gd](../../../tools/capture/screen_grab.gd)
- [tools/capture/pixel_runs.py](../../../tools/capture/pixel_runs.py)
