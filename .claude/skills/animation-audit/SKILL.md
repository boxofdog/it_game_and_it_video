---
name: animation-audit
description: Audit the Imp and villagers for springy, expressive, smooth motion, jitter, broken geometry and clipping, including how each move hands in from and out to regular motion and whether it triggers reliably. Use for “audit the motion”, “animation audit”, or a request to check a clip, contact or transition for stiffness, pops or intersections.
---

## Procedure

1. Name the action, intended feeling and contact points. Include entry, peak, recovery and exit. Name what it hands in from and out to (clip, phase, blend length, the motor's timing) and the inputs that trigger it. With no scope, scan both templates in full, then prioritize flagged moments and recent changes for live review. State what you actually watched. Audit only unless fixes were requested.
2. Run the [scanner](../../../tools/animation_audit.gd) from the repo root. Substitute the imported clip names or omit `-- run stop` for all clips. For procedural moves such as the ledge teeter, scan the underlying gait and reproduce the move live.

   ```sh
   godot --headless --fixed-fps 60 -s res://tools/animation_audit.gd -- run stop
   ```

   Each line gives the rig, clip, sample count and peaks. Frame zero is the first pose. Divide by 60 for seconds at native speed. Check adjacent frames too. Invalid transforms, missing poses, skins or requested clips fail the run. Motion peaks are leads. A large turn can sell a pivot. A tiny head spring can suit a held pose.

   It also prints a `handoff` line for each join in its `HANDOFFS` table (keep it in step with the visual). It reports the largest joint gap between the end of one clip and the start of the next, and how many degrees per frame the blend spreads it over. `cut` means faster than the blend can hide. From a loop it gives the worst and the median phase. Add a row for any new transition clip.

3. Run [test-suite](../test-suite/SKILL.md) for the scenario. Start with `characters movement_flow template_bodies`. Add `stairs` for treads, `reactions` for walls, water or ledges, `villager_states` for falls and recovery, `face_keys` for expressions, or `camera_snap pixel_scale` for display jitter.
4. Use [gameplay-capture](../gameplay-capture/SKILL.md). Record the approach through the settle at real speed, with the regular motion on both sides of the move in shot. Repeat loops across the seam. Interrupt, reverse and change speed mid-action where allowed. Try both sides, the fastest legal approach and relevant terrain boundaries. Drive real input patterns: a keyboard's late second key, both keys briefly held, a stick swept rather than snapped. Compare the Imp and a villager for shared motion. Include affected head shapes, gear and props.
5. Watch through the normal game camera first. Replay slowly and inspect consecutive frames from a second angle for occluded contacts. Compare the body against a fixed landmark to separate camera stepping from joint jitter. Use the checks below.
6. Report confirmed defects first, then suspected issues and coverage gaps. Give the rig, inputs, terrain, frame or time, body part, measured extent when available and a GIF or frame strip. Rate each check **clear**, **issue** or **unverified** with brief evidence. When fixing, preserve a failing example, add a [regression check](../measure-it/SKILL.md) and repeat the same capture and tests.

## Project conventions

| Check | What to look for |
|---|---|
| Spring | Weight gathers before release. The heavy head and loose arms trail, overshoot and settle with diminishing swings. Preserve volume. For a slow one-peg teeter, look for the spine rocking and head tucking and tipping back without pumping the whole body. |
| Expression | Pause at anticipation and peak. Can you read the intent from the silhouette at game pixel size? Check gaze, lids, hand shapes, asymmetry and hold time. Keep the Imp’s hair and outline continuous through turns. |
| Continuity | Follow head, hands and pegs along their arcs. Look for a one-frame jump, alternating shake, dead pause, phase reset or foot skate. Check the support peg through pivots and the slide across slope to flat. Distinguish intentional impacts from stray frames. |
| Transitions | The move starts from the pose and momentum it interrupts and ends on the pose the next motion needs: no pre-posed first frame, no neutral stand before the stride, no gait restarting from phase 0. The body's own turn eases in and out instead of running at a flat rate and stopping dead. At real speed the whole move reads, not only in stills or slow motion. Frame-by-frame, look for the cut on entry and the dead beat on exit. |
| Triggering | The move fires every time the player means it, from keyboard, stick and an AI brain alike. Check gaps and overlaps between keys, speed thresholds crossed while braking, and brief releases mid-move. A move that fires inconsistently feels like a bad animation. |
| Geometry and contact | Look for pinching, inversion, stretching, seams and detached parts. Check limbs against head and coat, palms and soles against each tread, shoulder against wall, seat against slope, horns and held objects against scenery and ground. Inspect floating as well as penetration. |

## Tools

The [audit test](../../../tests/test_animation_audit.gd) samples standalone clips with skeleton modifiers, including loop seams. It reports bone travel and rotation, abrupt reversals, repeated chatter, head spring, the arm/head guard proxy, [skinned depth](../../../tools/skinned_floor.gd) below a flat reference plane and the pose gap at each clip handoff. [capture_pivot.gd](../../../tools/capture/capture_pivot.gd) is a worked live example: per-frame phase, clip, peg drift, depth, head lead and pops across a transition, from scripted input (including a keyboard gap). The motor, actual terrain, face shapes, effects and arbitrary mesh collisions need live review. A headless pass alone leaves visual quality unverified.
