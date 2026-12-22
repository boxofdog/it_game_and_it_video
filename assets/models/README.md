# Asset authoring

## Scale and files

- One Blender unit equals one metre. Use Z up and face −Y in Blender front view. In Godot or Blockbench face −Z. For Blockbench use 16 pixels per metre.
- Use bold shapes and crisp textures around 16–32 pixels per metre. Subdivide large flat surfaces every 1–2 m for world curvature.
- Export props and characters as binary glTF with +Y Up and Apply Modifiers. Put each model in `assets/models/<name>/<name>.glb`.
- Store PNGs in `assets/textures`, OGG music and WAV/OGG effects in `assets/audio`, UI in `assets/ui` and fonts in `assets/fonts`.
- Commit source assets and Godot’s adjacent `.import` files. Leave the generated `.godot` cache out of Git.

## Character templates

These conventions remain provisional through CHAR-06. See [character sources and tests](../../docs/TECHNICAL.md#characters).

- Start from [the owner’s source](character_template/character_template_source.blend). The [rig script](../../tools/blender/rig_character_template.py) documents Blender requirements and invocation.
- **Back up manual edits before regenerating.** The script overwrites the rigged templates. For hand edits, open the rigged Blender file and re-export directly.
- Apply anatomy changes, including the rounded seat, before copying the villager. Both templates share rig, weights, proportions and clips. Keep coat, collar, colors and void effects separate.
- The placeholder coat replaces covered body surfaces to prevent outline bleed. For swappable outfits, consider hiding covered body regions at runtime.
- [Test rig](../../tools/make_test_rig.gd) assets are disposable. Keep them while swap tests use them.

## Sculpt a villager head

1. Open [villager_skull.blend](villager_template/villager_skull.blend). Use the locked body for scale. The generator preserves an existing skull file.
2. Sculpt the full-detail head with its origin at the neck. Keep the object named `Head` and the eyes separate with material `Char_Eyes`.
3. Hand off for rigging, mesh reduction and face keys. Retain enough geometry for the eyes to bend.
4. For a fixed head, weight the mesh fully to `head`. Mount a separate head at `attach_neck`.

## Rig

- Aim for a stubby 1.1–1.3 m character. Its collision is fitted to the torso and head as it loads. Put the origin on the floor between the feet. Apply mesh and armature transforms. Limit each vertex to four bone influences.
- Spine runs from `hips` through optional `lower_back` and `midsection` to `chest`, then `head` at the neck. Share chest movement down the spine.
- Use Blender’s `.L` and `.R` suffixes. Legs run from `thigh` to `shin` to `foot` at the ankle.
- Arms run from `upper_arm` through `forearm` to `hand`. Distribute bends over `forearm_mid` and `forearm_end`. Preserve the round cross-section. A clip may stretch an arm by sliding its joints apart (`long` in the rig script): no scaling, so it keeps its thickness.
- Extend each separate arm into a ball at the upper torso corner. Start the upper arm bone there and weight the tube only to arm bones so the shoulder can swivel.
- `skull` under `head` sits at the head sphere’s center and carries the whole ball: a ball joint. The game spins it (a subjugated villager’s twitches) and nothing else moves. `head` is the neck that clips nod. The script rips the ball from the body’s neck stub and caps its underside.
- Only `be_subjugated` keys the skull (the head spinning round); other clips leave it be.
- Optional `eyes` under `skull` sits at the same center and drives only the eyes. Point `belly` and `bum` upward under `hips` for soft motion.
- Neck, hands, body and head mounts derive from the rig. Parent named empties such as `attach_face` or `attach_back` to a bone for custom mounts. Use `visual.mount(point, scene)`.

## Face keys

| Key | Pose |
|---|---|
| `blink` | Fully closed eyes |
| `scowl` | Lids slant down toward the nose |
| `cheery` | Even hollow arches, at least two screen pixels thick from the game camera |
| `annoyed` | Flat upper edge and furrowed brow |
| `wide` | Popped wide open into big ovals: insisting on attention |
| `sad` | Lids slant down at the outer corners, the scowl reversed (proposal) |
| `squint_r` | Right eye only, squeezed from below while the fist rubs that cheek (`fidget_scratch`) |
| `splay` | Original dark eye pills rotate apart on the ball at lock-up |
| `spin_smear` · `spin_ring` | Skull compression stretches the dark pills, then the purple and white disks. Swap halfway through the spin as the face turns away. |
| `subjugated` | Eyes become perfect circles, stark white (`Char_SubEye`, glowing past the tonemapper) ringed in the Imp's purple (`Char_SubEyeRing`), far apart toward the sides of the head; the dark pills sink out of sight. Villagers only, after the spin |
| `sub_wince` | On top of `subjugated`: the right eye's white and ring squeeze half-shut from the bottom, a flat lid edge across the middle. The Blinker flicks it on at random every 3–8 s, once the eyes are fully subjugated |
| `sub_blink` | The subjugated eyes shut: the whites flatten to nothing and the purple rings squeeze to a slit. The Blinker blinks with it only when forced (cleansing) |

Check both templates with [body and clip parity](../../tests/test_template_bodies.gd) and [expression tests](../../tests/test_face_keys.gd).

## Animation and import

- Use the [GLB wrapper](../../scripts/characters/glb_character_visual.gd) for action names, loops and transitions. It ignores armature prefixes.
- Keep planted feet still. Cadence follows the planted travel of `foot.L`. Use brief contacts and a little float for short legs.
- With IK, let the pelvis shift. Without IK, move hips vertically during contact. Keep the bob smooth and the inside peg planted through pivots.
- Start each walk settle on its planted foot. End one-shots at rest where appropriate. Leave secondary motion and head clearance to the runtime.
- Keep UVs when painting in Blockbench. Export animated models from Blender with animations enabled, matching Godot’s sampling rate.
- Disable each clip’s lossy Optimizer in the Import dock. Match the [template import](character_template/character_template.glb.import) and assign the GLB to **Visual Scene**.
