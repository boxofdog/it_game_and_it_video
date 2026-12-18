---
name: villager-head
description: Take an animal head the owner has sculpted on villager_skull.blend and
  rig it onto a villager with the full shared animation set and every
  face key. Use when the owner says the skull's back or hands over a new
  head.
---

## Procedure

1. Read the owner's `villager_skull.blend`: object `Head`, eyes as separate pieces with the `Char_Eyes` material.
2. Run the rig-templates skill so the head is decimated, weighted and given `blink`, `scowl`, `cheery` and `annoyed`.
3. Run the face-key checks ([test_face_keys](../../../tests/test_face_keys.gd)) and the template parity test.
4. Capture the head blinking, through each face key, walking and tumbling.
5. Send it to the owner; ship once approved.

## Project conventions

- [Models README: villager template](../../../assets/models/README.md)

## Tools

- [tools/blender/rig_character_template.py](../../../tools/blender/rig_character_template.py)
- [tools/capture/capture_faces.gd](../../../tools/capture/capture_faces.gd)
