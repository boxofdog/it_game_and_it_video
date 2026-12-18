---
name: rig-templates
description: Regenerate the rigged character and villager templates (meshes, rig,
  every animation clip, face keys) from the owner's Blender source with
  the project's rig script. Use when the owner says rig, or after
  changing the rig script, an animation or a face key.
---

## Procedure

1. Edit [rig_character_template.py](../../../tools/blender/rig_character_template.py) (animations are code there).
2. Run it into a scratch folder with the existing `villager_skull.blend` copied in, then copy the character and villager `.blend`/`.glb` into `assets/models/`. Check the skull file is byte-identical afterwards.
3. Read the script's log for its own checks (eye pills, ground contact, elbow limits).
4. Re-import in Godot and run the character suites (`characters`, `template_bodies`, `face_keys`, `villager_states`).
5. Capture the changed motion with the gameplay-capture skill.

## Project conventions

- Never overwrite `villager_skull.blend`: it is the owner's sculpt in progress.
- The source `.blend` keeps full detail; the script decimates (arms and eyes more gently).
- [Models README](../../../assets/models/README.md) holds the rig conventions.

## Tools

- [tools/blender/rig_character_template.py](../../../tools/blender/rig_character_template.py) (Blender 5 or the `bpy` module)
- [tests/test_template_bodies.gd](../../../tests/test_template_bodies.gd)
