---
name: animation-audit
description: Audit the Imp and villagers for springy, expressive, smooth motion, jitter, broken geometry and clipping. Use for “audit the motion”, “animation audit”, or a request to check a clip, contact or transition for stiffness, pops or intersections.
---

## Procedure

1. Name the action, intended feeling and contact points. Include entry, peak, recovery and exit. With no scope, scan both templates in full, then prioritize flagged moments and recent changes for live review. State what you actually watched. Audit only unless fixes were requested.
2. Run the [scanner](../../../tools/animation_audit.gd) from the repo root. Substitute the imported clip names or omit `-- run stop` for all clips. For procedural moves such as the ledge teeter, scan the underlying gait and reproduce the move live.

   ```sh
   godot --headless --fixed-fps 60 -s res://tools/animation_audit.gd -- run stop
   ```

   Each line gives the rig, clip, sample count and peaks. Frame zero is the first pose. Divide by 60 for seconds at native speed. Check adjacent frames too. Invalid transforms, missing poses, skins or requested clips fail the run. Motion peaks are leads. A large turn can sell a pivot. A tiny head spring can suit a held pose.

3. Run [test-suite](../test-suite/SKILL.md) for the scenario. Start with `characters movement_flow template_bodies`. Add `stairs` for treads, `reactions` for walls, water or ledges, `villager_states` for falls and recovery, `face_keys` for expressions, or `camera_snap pixel_scale` for display jitter.
4. Use [gameplay-capture](../gameplay-capture/SKILL.md). Record the approach through the settle at real speed. Repeat loops across the seam. Interrupt, reverse and change speed mid-action where allowed. Try both sides, the fastest legal approach and relevant terrain boundaries. Compare the Imp and a villager for shared motion. Include affected head shapes, gear and props.
5. Watch through the normal game camera first. Replay slowly and inspect consecutive frames from a second angle for occluded contacts. Compare the body against a fixed landmark to separate camera stepping from joint jitter. Use the checks below.
6. Report confirmed defects first, then suspected issues and coverage gaps. Give the rig, inputs, terrain, frame or time, body part, measured extent when available and a GIF or frame strip. Rate each check **clear**, **issue** or **unverified** with brief evidence. When fixing, preserve a failing example, add a [regression check](../measure-it/SKILL.md) and repeat the same capture and tests.

## Project conventions

| Check | What to look for |
|---|---|
| Spring | Weight gathers before release. The heavy head and loose arms trail, overshoot and settle with diminishing swings. Preserve volume. For a slow one-peg teeter, look for the spine rocking and head tucking and tipping back without pumping the whole body. |
| Expression | Pause at anticipation and peak. Can you read the intent from the silhouette at game pixel size? Check gaze, lids, hand shapes, asymmetry and hold time. Keep the Imp’s hair and outline continuous through turns. |
| Continuity | Follow head, hands and pegs along their arcs. Look for a one-frame jump, alternating shake, dead pause, phase reset or foot skate. Check the support peg through pivots and the slide across slope to flat. Distinguish intentional impacts from stray frames. |
| Geometry and contact | Look for pinching, inversion, stretching, seams and detached parts. Check limbs against head and coat, palms and soles against each tread, shoulder against wall, seat against slope, horns and held objects against scenery and ground. Inspect floating as well as penetration. |

## Tools

The [audit test](../../../tests/test_animation_audit.gd) samples standalone clips with skeleton modifiers, including loop seams. It reports bone travel and rotation, abrupt reversals, repeated chatter, head spring, the arm/head guard proxy and [skinned depth](../../../tools/skinned_floor.gd) below a flat reference plane. The motor, actual terrain, face shapes, effects and arbitrary mesh collisions need live review. A headless pass alone leaves visual quality unverified.
