# Skills

Skills are routines the owner can start with a short phrase. Each one lives under [.claude/skills](../.claude/skills) and is symlinked in [.agents/skills](../.agents/skills) for Codex and Gemini/Antigravity. Every agent follows the skill plus [WORKFLOW.md](WORKFLOW.md) (only Gemini is barred from animation skills; see [GEMINI.md](../GEMINI.md)). Chain them freely: "rig, then capture the smize, then ship". When a routine repeats, add a skill.

## Basic

These are general routines that would carry over to any game project.

| Skill | Say | What it does |
|---|---|---|
| [gameplay-capture](../.claude/skills/gameplay-capture/SKILL.md) | capture · GIF · contact sheet · compare · story | Records clips through the game camera and sends a GIF, sheet or side-by-side. |
| [live-check](../.claude/skills/live-check/SKILL.md) | live check *resolution* | Grabs the real screen and checks the pixels are even blocks. |
| [test-suite](../.claude/skills/test-suite/SKILL.md) | suite · quick suite | Runs every test (about a minute) or just the changed area's. |
| [measure-it](../.claude/skills/measure-it/SKILL.md) | measure it | Turns an eyeballed quality into a test in player-visible units. |
| [bisect-failure](../.claude/skills/bisect-failure/SKILL.md) | bisect | Finds whose change broke a test before touching anything. |
| [reset-and-reassess](../.claude/skills/reset-and-reassess/SKILL.md) | reset and reassess · step back · sanity check | Stops a snowballing rabbit hole, re-reads the actual request, drops sunk-cost detours and picks the simplest path. |
| [durable-fix](../.claude/skills/durable-fix/SKILL.md) | durable fix | Fixes the cause so it survives reshaping or retexturing. |
| [simplify](../.claude/skills/simplify/SKILL.md) | simplify · simplify *area* | Cleans up duplication, tangled logic and wasted work while preserving behavior. |
| [owner-review](../.claude/skills/owner-review/SKILL.md) | proposal · park · hold · flavor | Keeps creative calls and writing with the owner. |
| [ship](../.claude/skills/ship/SKILL.md) | ship | Pull, test, docs, version, commit with evidence, push, report. |
| [status-report](../.claude/skills/status-report/SKILL.md) | status | Lists what shipped, what's unverified and what's waiting on the owner. |

## Bespoke

These only make sense for this game, its characters and its pipeline.

| Skill | Say | What it does |
|---|---|---|
| [rig-templates](../.claude/skills/rig-templates/SKILL.md) | rig | Regenerates the character and villager templates from Blender. Never touches the skull. |
| [villager-head](../.claude/skills/villager-head/SKILL.md) | skull's back | Rigs the owner's sculpted animal head onto a villager. |
| [shared-animation](../.claude/skills/shared-animation/SKILL.md) | shared animation *clip* | Adds a clip every villager gets. Imp-only extras stay his. |
| [animation-audit](../.claude/skills/animation-audit/SKILL.md) | audit the motion · animation audit *clip* | Checks spring, expression, jitter, clipping, the handoffs in and out of each move and whether it triggers reliably, on both rigs. |
| [face-key](../.claude/skills/face-key/SKILL.md) | face key *name* | Adds an expression to every head, measured at pixel size, with no blinking during it. |
| [debug-toggle](../.claude/skills/debug-toggle/SKILL.md) | debug toggle *thing* | Adds a debug menu control or readout, with its test. |

## Tools the skills use

- [tools/run_tests.sh](../tools/run_tests.sh): the test runner.
- [tools/capture](../tools/capture): capture base and example, encoder, live check.
- [tools/blender](../tools/blender): rig and animation generation.
