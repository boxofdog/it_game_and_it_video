# Skills

Short terms the owner can say to start a known routine. Any agent working here follows the routine as written, plus the [workflow](WORKFLOW.md). Combine them freely ("rig, then capture the smize"). Add a term when a routine repeats.

## See it

| Say | What happens |
|---|---|
| **capture** *thing* | A GIF of *thing* through the game camera at the [configured viewport size](../project.godot), with cursor look off. Sent to the owner. Reusable scripts live in [tools](../tools) (`capture_*.gd`). |
| **contact sheet** *thing* | A grid of stills from a capture, to judge poses frame by frame. |
| **compare** *A* **vs** *B* | Side-by-side captures, same scene and camera, labelled. Use it for before/after or two options. |
| **live check** | A grab of the real screen at a named resolution. Pixel runs are counted, so the game's pixels must be even squares. |
| **story** *beats* | One continuous capture of several beats in order, such as "fall a third time, tantrum, stomp". |

## Check it

| Say | What happens |
|---|---|
| **suite** | Every headless test in [tests](../tests) runs (see the [README](../README.md#headless-tests)). The report gives pass counts and any failures. |
| **quick suite** | Only the tests for the area just changed. |
| **measure it** | A test measures the thing at the game's own pixel size or in game units, so a reshape or retexture can't quietly break it ([face keys](../tests/test_face_keys.gd) is the pattern). |
| **bisect** *failure* | Find out whose change caused a failure: run the other side's commit alone before blaming or touching it. |
| **status** | What shipped since the last version, what's unverified, and the open owner decisions (proposals awaiting review). |

## Build it

| Say | What happens |
|---|---|
| **durable fix** | Fix the cause, not the symptom: nothing tuned to today's pixels, textures or vertex counts. Works after the owner reshapes or retextures. |
| **debug toggle** *thing* | A button or toggle in the [debug menu](../scripts/debug_menu.gd) for *thing*, with a check in its [test](../tests/test_debug_menu.gd). |
| **proposal** *idea* | Build it, but mark it "proposal, awaiting owner review" in [Design](DESIGN.md) until the owner approves. |
| **park** *idea* | Write it in [Dev Ideas](DEV_IDEAS.md) only; build nothing. |
| **feature** *name* | Add or update its entry, status and prerequisites in [Features](FEATURES.md). |

## Characters and art

| Say | What happens |
|---|---|
| **rig** | Regenerate the templates with the [rig script](../tools/blender/rig_character_template.py), with test captures. The villager skull is never overwritten ([models README](../assets/models/README.md)). |
| **skull's back** | The owner has sculpted an animal head on `villager_skull.blend`. Rig it onto a villager with every face key and clip, then capture it. |
| **shared animation** *clip* | A clip in the shared set every villager gets, with a preview in the debug menu. The Imp's own extras (the void plume) stay his. |
| **face key** *name* | A new expression shape key on every head, eased in by the [Blinker](../scripts/characters/blinker.gd). Blinking pauses during it, and it's measured at pixel size. |
| **imp only** *thing* | Applies to the Imp, not villagers, such as smoke or tantrum effects. |

## Ship it

| Say | What happens |
|---|---|
| **ship** | Pull, run the docs check, bump the version, commit with evidence, push to `main`, and report the version, what changed and what's unverified ([workflow](WORKFLOW.md#verify-and-ship)). |
| **hold** | Commit nothing yet. Show the result and wait for the owner. |
| **flavor** *spot* | Leave a clearly marked placeholder for the owner's own words. Agents never write flavor text. |
