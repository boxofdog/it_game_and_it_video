# Technical reference

The implementation is authoritative. Follow the links for settings and details.

Planned developer tool: [dialogue coverage specification](DIALOGUE_COVERAGE.md).

| System | Source |
| --- | --- |
| Entry point and UI | [main scene](../scenes/main.tscn) |
| Input | [project settings](../project.godot) |
| Characters | [motor](../scripts/characters/character_motor.gd), [player controller](../scripts/characters/player_controller.gd), [visuals](../scripts/characters/character_visual.gd), [placeholders](../scenes/characters/visuals), [model conventions](../assets/models/README.md), [tests](../tests/test_characters.gd) |
| Death | [death screen](../scripts/death_screen.gd) |
| Camera and pixel rendering | [camera](../scripts/iso_camera.gd), [display](../scripts/pixel_display.gd) |
| World curvature | [material adapter](../scripts/world_curve.gd), [shader](../shaders/world_curved.gdshader) |
| Terrain and collision | [grid](../scripts/world_grid.gd), [map authoring](../assets/maps/README.md) |
| Procedural wilds | [generator](../scripts/world_generator.gd), [conifer mesh](../scripts/conifer_mesh.gd) |
| Village layout and cabins | [level](../scenes/levels/test_level.tscn), [reusable cabin](../scenes/props/cabin.tscn) |
