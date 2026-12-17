# Technical reference

The implementation is authoritative. Follow the links for settings and details.

See the [dialogue coverage specification](DIALOGUE_COVERAGE.md).

| System | Source |
| --- | --- |
| Entry point and UI | [main scene](../scenes/main.tscn) |
| Input | [project settings](../project.godot) |
| Characters | [motor](../scripts/characters/character_motor.gd), [player controller](../scripts/characters/player_controller.gd), [visuals](../scripts/characters/character_visual.gd), [idle fidgets](../scripts/characters/idle_fidgets.gd), [ragdoll, get-up and tantrum](../scripts/characters/ragdoll.gd) and its [pose blend](../scripts/characters/pose_fade.gd), [villager brain and debug modes](../scripts/characters/villager_brain.gd) ([tests](../tests/test_villager_states.gd)), [void head](../scripts/characters/void_head.gd) and its [shaders](../shaders/void_puff.gdshader), [contact shadow](../scripts/characters/blob_shadow.gd) and its [shader](../shaders/blob_shadow.gdshader), [head guard](../scripts/characters/head_guard.gd), [placeholders](../scenes/characters/visuals), [model conventions](../assets/models/README.md), [player model](../assets/models/character_template), [Blender rigging and animation](../tools/blender/rig_character_template.py), [tests](../tests/test_characters.gd), [movement flow tests](../tests/test_movement_flow.gd) |
| Character reactions | [Wall contact, teeter and wading](../scripts/characters/balance.gd), [gaze springs](../scripts/characters/follow_through.gd), [runtime mouse toggle `Controller.mouse_look`](../scripts/characters/player_controller.gd), [tests](../tests/test_reactions.gd) |
| Stairs | [tread profile](../scripts/world_grid.gd), [body movement](../scripts/characters/glb_character_visual.gd), [hand and foot contacts](../scripts/characters/stair_contacts.gd), [crossing tests](../tests/test_stairs.gd) |
| Death | [death screen](../scripts/death_screen.gd) |
| Debug menu (F1 / controller Back) | [menu: version, teleports, idles, speed, villager modes (Testing, Static, Motionless), villager animations (shared clips, grumpy stomp, scowl), ragdolls and the Imp's tantrum, display toggles (outline, curve, camera drift, the Imp's cursor look), info readout](../scripts/debug_menu.gd), [tests](../tests/test_debug_menu.gd) |
| Camera and pixel rendering | [camera](../scripts/iso_camera.gd), [display](../scripts/pixel_display.gd), [camera snap tests](../tests/test_camera_snap.gd) |
| World curvature and toon look | [material adapter](../scripts/world_curve.gd), [shader](../shaders/world_curved.gdshader), [character outline](../shaders/world_outline.gdshader) (on [hull bodies](../shaders/world_curved_hull.gdshader)), [world outline](../shaders/screen_outline.gdshader) (added by the [camera](../scripts/iso_camera.gd); characters are kept out of it by a stencil [mask](../shaders/outline_mask.gdshader), [smoke mask](../shaders/void_puff_mask.gdshader)), [shared](../shaders/world_curve.gdshaderinc) |
| Terrain and collision | [grid](../scripts/world_grid.gd), [map authoring](../assets/maps/README.md) |
| Procedural wilds | [generator](../scripts/world_generator.gd), [conifer mesh](../scripts/conifer_mesh.gd) |
| Test range (current level) | [level](../scenes/levels/test_range.tscn), [maps](../assets/maps/README.md), [wall](../scenes/props/test_wall.tscn), [blank house](../scenes/props/blank_house.tscn), [static villager](../scenes/characters/test_villager.tscn), [tests](../tests/test_range.gd) |
| Dialogue data and coverage | [data format and command](../data/dialogue/README.md), [conditions](../scripts/dialogue/dialogue_conditions.gd), [database](../scripts/dialogue/dialogue_database.gd), [selector](../scripts/dialogue/dialogue_selector.gd), [save and memory bridge](../scripts/dialogue/villager_dialogue.gd) and its [tests](../tests/test_villager_dialogue.gd), [analyzer](../scripts/dialogue/dialogue_coverage.gd), [report tool](../tools/dialogue_coverage.gd), [tests](../tests/test_dialogue_coverage.gd) |
| Villagers and saves | [data, adding villagers and access](../data/villagers/README.md), [catalog](../scripts/villagers/villager_catalog.gd), [per-save state](../scripts/villagers/villager_state.gd), [save file](../scripts/save/save_file.gd), [GameState autoload](../scripts/save/game_state.gd), [inspection tool](../tools/villagers.gd), [tests](../tests/test_villagers.gd) |
