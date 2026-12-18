---
name: debug-toggle
description: Add a button, toggle or readout to the in-game debug menu (F1) for
  testing a feature, with a check in the debug menu test. Use when the
  owner says debug toggle or needs a way to trigger or inspect something
  in play.
---

## Procedure

1. Add a `set_<thing>()` (or action) function to [debug_menu.gd](../../../scripts/debug_menu.gd) that calls the feature's own API.
2. Add the control to the right section (Display, Villager animations, Idle animations...).
3. If it reports state, add a line to the info readout.
4. Add a check to [test_debug_menu](../../../tests/test_debug_menu.gd) that the control reaches the feature.
5. Update the menu's line in the [technical index](../../../docs/TECHNICAL.md) if the menu's scope changed.

## Project conventions

- The menu is a testing tool, not part of the game; it builds itself in code.

## Tools

- [scripts/debug_menu.gd](../../../scripts/debug_menu.gd)
- [tests/test_debug_menu.gd](../../../tests/test_debug_menu.gd)
