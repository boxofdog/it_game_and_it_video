# Technical index

<!-- mirror:headless-tests -->
<a id="shared-headless-tests"></a>

> - Import a fresh checkout with `godot --headless --editor --import`.
> - Run a suite with `godot --headless --fixed-fps 60 -s res://tests/<test>.gd`.
> - Run them all, or some by name, with `tools/run_tests.sh` (set `GODOT` to the binary). The whole suite takes about a minute.

<!-- links -->
[Source · README.md](../README.md#shared-headless-tests) · [docs/TECHNICAL.md](TECHNICAL.md#shared-headless-tests)
<!-- /shared -->

## Game and display

| System | Sources | Checks |
|---|---|---|
| Entry and input | [Main](../scenes/main.tscn) · [Bindings](../project.godot) · [Controls in use](../scripts/input_mode.gd) · [Hints](../scripts/ui/controls_hint.gd) · [Debug menu](../scripts/debug_menu.gd) | [Controls](../tests/test_controls.gd) · [Menu](../tests/test_debug_menu.gd) |
| Full map | [View and controls](../scripts/ui/map_view.gd) · [Material shading](../shaders/world_curved_body.gdshaderinc) · [Edge fade](../shaders/map_edge.gdshader) · [Camera](../scripts/iso_camera.gd) | [Map](../tests/test_map.gd) |
| Pixel rendering | [Camera](../scripts/iso_camera.gd) · [Display and screen scaling](../scripts/pixel_display.gd) | [Camera snap](../tests/test_camera_snap.gd) · [Screen sizes](../tests/test_pixel_scale.gd) |
| Curvature | [Adapter](../scripts/world_curve.gd) · [Shared shader](../shaders/world_curve.gdshaderinc) · [Toon material](../shaders/world_curved.gdshader) | |
| Outlines | [World](../shaders/screen_outline.gdshader) · [Character](../shaders/world_outline.gdshader) · [Hull](../shaders/world_curved_hull.gdshader) · [Mask](../shaders/outline_mask.gdshader) · [Smoke mask](../shaders/void_puff_mask.gdshader) | |

## Characters

| System | Sources | Checks |
|---|---|---|
| Movement | [Motor](../scripts/characters/character_motor.gd) · [Controller](../scripts/characters/player_controller.gd) · [Turn steps](../scripts/characters/turn_steps.gd) · [Idles](../scripts/characters/idle_fidgets.gd) · [Flop](../scripts/characters/flop.gd) | [Movement](../tests/test_movement_flow.gd) · [Flop](../tests/test_flop.gd) |
| Visuals | [Interface](../scripts/characters/character_visual.gd) · [Animation](../scripts/characters/glb_character_visual.gd) · [Placeholders](../scenes/characters/visuals) | [Characters](../tests/test_characters.gd) · [Animation audit](../tests/test_animation_audit.gd) |
| Models | [Authoring](../assets/models/README.md) · [Template](../assets/models/character_template) · [Rig generation](../tools/blender/rig_character_template.py) | [Parity](../tests/test_template_bodies.gd) |
| Items | [Registry](../scripts/items/item_registry.gd) · [Item](../scripts/items/item.gd) · [Hands](../scripts/items/item_holder.gd) · [Stick](../scripts/items/stick.gd) · [Stick scene](../scenes/items/stick.tscn) · [Imp’s stash](../scripts/characters/void_stash.gd) · [Stuffing pose](../scripts/characters/stuff_pose.gd) · [Void blanket](../scripts/characters/void_blanket.gd) · [Villager’s pocket](../scripts/items/pocket.gd) | [Items](../tests/test_items.gd) · [Stash](../tests/test_stash.gd) · [Capture](../tools/capture/capture_stick.gd) |
| Emotes and abilities | [Emotes](../scripts/characters/emotes.gd) · [Abilities](../scripts/characters/abilities.gd) · [Picker](../scripts/ui/wheel_picker.gd) · [Emote picker](../scripts/ui/emote_picker.gd) · [Ability picker](../scripts/ui/ability_picker.gd) · [Corner HUD](../scripts/ui/corner_hud.gd) · [Wisp](../scripts/characters/void_blanket.gd) · [Melting and budding](../scripts/characters/void_buds.gd) · [Wisp’s path](../scripts/characters/wisp_path.gd) · [Pictures](../assets/ui/README.md) | [Emotes](../tests/test_emotes.gd) · [Abilities](../tests/test_abilities.gd) · [Wisp](../tests/test_wisp.gd) · [Emote capture](../tools/capture/capture_emotes.gd) · [Ability capture](../tools/capture/capture_abilities.gd) |
| Gaze and reactions | [Balance](../scripts/characters/balance.gd) · [Follow-through](../scripts/characters/follow_through.gd) · [Head clearance](../scripts/characters/head_guard.gd) | [Reactions](../tests/test_reactions.gd) · [Wall brace capture](../tools/capture/capture_brace.gd) |
| Expressions | [Face keys](../scripts/characters/blinker.gd) | [Poses](../tests/test_face_keys.gd) |
| Effects | [Void head](../scripts/characters/void_head.gd) · [Ink shape](../shaders/void_ink.gdshaderinc) · [Black](../shaders/void_puff.gdshader) · [Purple rim](../shaders/void_puff_rim.gdshader) | [Void smoke](../tests/test_void_smoke.gd) |
| Villagers and physics | [Brain and modes](../scripts/characters/villager_brain.gd) · [Ragdoll](../scripts/characters/ragdoll.gd) · [Fitting to the mesh](../scripts/characters/skin_fit.gd) · [Pose blending](../scripts/characters/pose_fade.gd) | [States](../tests/test_villager_states.gd) |
| Stairs | [Limb contacts](../scripts/characters/stair_contacts.gd) | [Crossings](../tests/test_stairs.gd) |

## World and saves

| System | Sources | Checks |
|---|---|---|
| Terrain | [Map authoring](../assets/maps/README.md) · [Grid](../scripts/world_grid.gd) · [Generator](../scripts/world_generator.gd) · [Conifers](../scripts/conifer_mesh.gd) · [Death](../scripts/death_screen.gd) | |
| Range | [Level](../scenes/levels/test_range.tscn) · [Wall](../scenes/props/test_wall.tscn) · [House](../scenes/props/blank_house.tscn) · [Villager](../scenes/characters/test_villager.tscn) | [Range](../tests/test_range.gd) |
| Placement | [Controls](../scripts/placement/entity_placer.gd) · [Footprints and insets](../scripts/world_objects.gd) · [Ghost](../shaders/placement_ghost.gdshader) · [Cube](../scenes/props/test_cube.tscn) · [Pond](../scripts/props/test_pond.gd) · [Overlook](../scripts/iso_camera.gd) | [Placement](../tests/test_placement.gd) · [Structures](../tests/test_structures.gd) · [Capture](../tools/capture_placement.gd) · [Structure capture](../tools/capture_structures.gd) · [Shooing capture](../tools/capture_shoo.gd) |
| Interiors | [Transit](../scripts/interiors/interior_transit.gd) · [Door](../scripts/interiors/house_door.gd) · [Room](../scripts/interiors/interior.gd) · [Basic room](../scenes/interiors/basic_interior.tscn) | [Interiors](../tests/test_interiors.gd) · [Capture](../tools/capture/capture_interior.gd) |
| Lighting | [Authoring](../data/lighting/README.md) · [Rig](../scripts/lighting/lighting_rig.gd) · [Preset](../scripts/lighting/lighting_preset.gd) · [Day cycle](../scripts/lighting/day_cycle.gd) · [Lamp](../scripts/lighting/practical_light.gd) · [Lantern](../scenes/props/lantern.tscn) · [Toon light](../shaders/world_curved_body.gdshaderinc) · [Ground mist](../scripts/lighting/ground_mist.gd) · [Mist shader](../shaders/ground_mist.gdshader) | [Lighting](../tests/test_lighting.gd) · [Capture](../tools/capture/capture_lighting.gd) · [Day capture](../tools/capture/capture_day.gd) · [Mist capture](../tools/capture/capture_mist.gd) |
| Persistence | [Sessions](../scripts/save/game_state.gd) · [Format](../scripts/save/save_file.gd) · [Terrain](../scripts/save/world_snapshot.gd) · [Clock](../scripts/save/world_clock.gd) | [Round trip](../tests/test_world_save.gd) |

## Villagers and dialogue

| System | Sources | Checks |
|---|---|---|
| Residents | [Authoring](../data/villagers/README.md) · [Catalog](../scripts/villagers/villager_catalog.gd) · [State](../scripts/villagers/villager_state.gd) · [Inspector](../tools/villagers.gd) | [Villagers](../tests/test_villagers.gd) |
| Conversation | [Authoring](../data/dialogue/README.md) · [Database](../scripts/dialogue/dialogue_database.gd) · [Conditions](../scripts/dialogue/dialogue_conditions.gd) · [Selection](../scripts/dialogue/dialogue_selector.gd) · [Memory](../scripts/dialogue/villager_dialogue.gd) | [Dialogue](../tests/test_villager_dialogue.gd) |
| Coverage | [Interpretation](DIALOGUE_COVERAGE.md) · [Analyzer](../scripts/dialogue/dialogue_coverage.gd) · [Report](../tools/dialogue_coverage.gd) | [Coverage](../tests/test_dialogue_coverage.gd) |
