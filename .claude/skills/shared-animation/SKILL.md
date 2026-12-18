---
name: shared-animation
description: Add an animation to the shared set every villager gets (alongside the
  Imp), with a preview button in the debug menu. Use when the owner says
  shared animation or asks for a move villagers should have too.
---

## Procedure

1. Author the clip in the rig script (see rig-templates); it lands in both templates.
2. If only the Imp may have part of it (void smoke, the plume), keep that in his scripts, not the clip.
3. Add it to the debug menu's villager animations list so it can be previewed.
4. Check parity: [test_template_bodies](../../../tests/test_template_bodies.gd) requires the villager to have every Imp clip.
5. Capture it on a villager and the Imp.

## Project conventions

- The shared set and the Imp-only extras are listed in the [Models README](../../../assets/models/README.md).

## Tools

- [scripts/debug_menu.gd](../../../scripts/debug_menu.gd)
- [tools/blender/rig_character_template.py](../../../tools/blender/rig_character_template.py)
