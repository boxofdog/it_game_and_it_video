# Character models (provisional conventions)

Proposal from `CHAR-02`; confirm or change once the first Blender character exists (`CHAR-06`). Code: [visual base](../../scripts/characters/character_visual.gd), [GLB wrapper](../../scripts/characters/glb_character_visual.gd).

## Blender setup
- 1 unit = 1 m, Z up. Stubby: player and villagers ~1.1–1.3 m tall, fitting the 0.35 m-radius collision capsule.
- Origin on the floor between the feet. The character looks at you in Front view (numpad 1), i.e. faces -Y.
- Apply all transforms (Ctrl+A → All Transforms) on mesh and armature before export.
- Painting in Blockbench is fine; keep the UVs and re-export the .glb from Blender.

## Rig
- Bone names (`.L`/`.R` suffixes, Blender style): `hips` (root) → `chest` → `head`, optionally with `lower_back` → `midsection` between `hips` and `chest` so the back curls (the template shares each `chest` move down them; `chest` is then the traps and shoulders); `upper_arm.L/R` → `forearm.L/R` → `hand.L/R` (the template puts `forearm_mid` and `forearm_end` between `forearm` and `hand`, sharing each elbow bend down them so the noodle arms curve and keep their thickness; clips bend at most 110° at the elbow); `thigh.L/R` → `shin.L/R` → `foot.L/R` (starting at the ankle). Optional `eyes` under `head`, at the head ball's centre, holding only the eyes (separate shapes sitting on the ball), so the game can roll them over it to look about. Optional soft parts under `hips`: `belly` and `bum` (pointing up; the game jiggles them on springs, and clips may squash them by scaling).
- The `head` bone starts at the neck. In game the head also turns on a limited gimbal (look up/down, side to side, tilt) about a point a little up inside it ([FollowThrough](../../scripts/characters/follow_through.gd)). One rig shared by all bodies lets animations be reused (`CHAR-03`).
- Modular heads: keep the head a separate object weighted 100% to `head`. Heads exported alone use an origin at the neck and mount on `attach_neck`.
- Blinking: a shape key named `blink` (eyes shut) on any mesh, the body's or a mounted head's, is blinked by the game ([Blinker](../../scripts/characters/blinker.gd)): every few seconds, as the head whips round, and shut through a sneeze. Skin weights: at most 4 bones a vertex.

## Attachment points
- Automatic from bones: `attach_neck` (head), `attach_hand_l/r` (hand.L/R), `attach_body` (chest), `attach_head` (top of the mesh above `head`).
- Override or add any with an empty named `attach_head`, `attach_face`, `attach_back`, etc., parented to a bone (Ctrl+P → Bone). Code uses `visual.mount(point, scene)` for hats, held items and heads.

## Animations
- Actions named `idle`, `walk`, `run` (looped, speed-matched to movement), plus one-offs like `pray`, `talk`, `wave`. Prefixes like `Armature|` are ignored.
- Optional transitions: `stop` (hard stop after a sustained sprint, ending at rest; keep the feet still once he has halted) `clamber` (looped, up stairs on all fours), `shake_off` (stopping to shake himself out, ending at rest), `sit_slide` (looped, after tripping downhill), `sit` (looped, sat calmly on the ground), `get_up`, `skid` (looped while braking into a turnaround), idle fidgets (`fidget_scratch`, `fidget_sneeze`, `fidget_hand`, `fidget_dust`, `fidget_sway`, `wave`, `wave_big`, `wave_both`; ending at rest, played by [IdleFidgets](../../scripts/characters/idle_fidgets.gd)) and `pivot_l` / `pivot_r` (0.3 s, turning round on the inside peg, which sits under his middle so it stays planted), `hairpin_l` / `hairpin_r` (0.33 s, spinning round a tight sprinting turn on the inside peg with a little hop). Lean, squash/stretch and head/arm follow-through are added in-game ([FollowThrough](../../scripts/characters/follow_through.gd)); see [GlbCharacterVisual](../../scripts/characters/glb_character_visual.gd).
- 30 fps (Godot samples imports at 30). Feet make cadence automatic: the game measures how far `foot.L` travels while planted and plays walk/run so it matches the character's speed.
- Planted feet must not slide. With IK legs the pelvis can bob, twist, tilt and sway freely; without IK, move the hips only up/down while a foot is planted. Keep the hip bob a smooth wave; a big or kinked bob reads as vibrating at walking cadence.
- Short legs need a fast cadence to keep up with walk (2 m/s) and sprint (4 m/s). A short foot contact with a float between steps (a skip) covers more ground per step and calms the cadence.
- After the first import, open the .glb in Godot's Import dock and turn off each animation's Optimizer (it is lossy), as `character_template` does.

## Export and use
- File → Export → glTF 2.0, format glTF Binary (.glb), +Y Up on, Apply Modifiers on, animations on. Save as `assets/models/<name>/<name>.glb`.
- Drag the .glb onto a character's **Visual Scene** in the Inspector. No other setup is needed.
- `character_template/`: the owner's model (`character_template_source.blend`, as made), rigged and animated by [rig_character_template](../../tools/blender/rig_character_template.py): scaled to 1.2 m, decimated to low poly for the faceted toon look, joints measured from the mesh, skinned by position, with hand-made idle, walk (a bouncy peg-step) and run, plus a priest's collar (separate `Collar` mesh: a small ring tucked up under the head, riding mostly with it) and a placeholder coat (`Coat`: his body's surface from just below the waist up, sleeves to the wrist, stood off 1.2 cm with the body's skin weights; the collar's colour; the body under it is cut away so its purple void outline can't poke out). Outfits later (`VILL-03`): rather than cutting the body per outfit, split it into regions (torso, upper arms, forearms...) and have each outfit name the regions it covers, for the game to hide while it's worn. In game, [VoidHead](../../scripts/characters/void_head.gd) turns the head, body and eye surfaces into the void, outlines the void in purple (his clothes keep the dark outline) and adds the smoke. Open `character_template.blend` to edit weights, animate or texture, then re-export; re-running the script overwrites it.
- `villager_template/`: made by the same script, for villagers: the same rig and every clip with a plain orb head (blank clay, dark eyes that blink, no collar), the head and eyes a separate `Head` object to swap for an animal head. `villager_skull.blend` is the full-detail orb head and eyes alone (origin at the neck, the villager body beside it locked as a reference): sculpt an animal head on it, keep the object named `Head` and the eyes as separate pieces with the `Char_Eyes` material, and hand it back to be rigged, decimated and given its `blink` key.
- `test_rig/` is disposable, generated by [make_test_rig](../../tools/make_test_rig.gd); delete it once real models exist.
