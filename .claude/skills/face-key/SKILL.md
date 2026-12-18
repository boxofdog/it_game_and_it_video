---
name: face-key
description: Add a facial expression as a shape key on every head (Imp and
  villagers), driven by the Blinker, readable at the game's pixel size,
  with blinking paused while it shows. Use when the owner says face key
  or asks for a new expression.
---

## Procedure

1. Build the key in the rig script from each eye pill's own outline, laid out as the game camera sees the face (see `cheery`).
2. Add it to the [Blinker](../../../scripts/characters/blinker.gd) (shape name, value, `emoting()`) and to the visual's easing.
3. Add debug toggles for the Imp and villagers.
4. Extend [test_face_keys](../../../tests/test_face_keys.gd): measured at pixel size, both eyes matching, no blinking while it shows. Extend the parity test's key list.
5. Run rig-templates, then capture it with [capture_faces.gd](../../../tools/capture/capture_faces.gd).

## Project conventions

- Keys must read at about two screen pixels or more; thin bands shimmer.
- [Models README: faces](../../../assets/models/README.md)

## Tools

- [tools/blender/rig_character_template.py](../../../tools/blender/rig_character_template.py)
- [tests/test_face_keys.gd](../../../tests/test_face_keys.gd)
