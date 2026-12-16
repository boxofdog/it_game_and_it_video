# Dialogue data

Everything villagers can say. The game and the [coverage report](../../docs/DIALOGUE_COVERAGE.md) read the same files, so the report always matches the game. All current content is `[sample]` placeholder: replace it freely.

## See the coverage report
```
godot --headless --path . -s res://tools/dialogue_coverage.gd
```
Open `reports/dialogue_coverage/index.html` (not committed; rerun any time). Data errors exit non-zero.

## Files
- `registry.json`: the states lines can depend on (`dimensions`), conversation `contexts`, choice `actions`, and `exclusions` (impossible states, each with a reason) / `unknown` (not designed yet). Provisional test values for now. Speakers (personalities, species, villagers) come from [villager data](../villagers/README.md).
- `entries/**/*.json`: the lines. Split files however you like (by villager, context, season...).
- `targets.json`: optional coverage goals; nothing is assumed without one. `scenarios.json`: repetition simulations.

## An entry
```json
{"id": "elk.greet.winter.1", "speaker": "species:elk", "context": "greeting",
 "when": {"season": "winter", "relationship": ">=30"}, "priority": 1,
 "text": "Brr. Good to see you, {player_name}."}
```
- `id`: unique and stable; never reuse one.
- `speaker`: `shared`, `personality:<id>`, `species:<id>` or `villager:<id>`.
- `context`: when it can start. Leave it out for follow-ups reached only through a choice.
- `text`, or `lines` for several bubbles in a row.
- `when` (optional): `"cult": "devoted"`, `"cult": ["recruited", "devoted"]` (any of), `"cult": "!devoted"` (not), `"relationship": "friendly"` (bucket), `">=30"`, `"10..40"`, `"has_met": false`. Several keys must all hold; use `{"any": [...]}`, `{"all": [...]}` and `{"not": {...}}` for more.
- `priority` (default 0): only the highest-priority eligible lines are picked; `weight` (default 1) for odds among them.
- `repeat` (optional): `{"cooldown": 3}` waits 3 conversations, `{"max_uses": 1}` plays once.
- `choices` (optional): `[{"id": "ask", "text": "What's wrong?", "next": "<entry id or end>", "when": {...}, "outcome": "<action>"}]`.

## State from the save
In the game, a dimension with `"from"` is read from the villager's save ([VillagerDialogue](../../scripts/dialogue/villager_dialogue.gd)); the rest (season, time of day, the gift just given) come from the game. The coverage report tries every value either way.
- `{"record": "cult"}`: their record (`cult`, `condition`, `residency`).
- `{"relationship": "affinity", "default": 0}`: how they regard the player.
- `{"memory": {...}}` on a `bool`: do they remember such an event? On an `enum`/`number`, add `"note": "feeling"` (and a `"default"`) for their note on the latest one. Filters: `kind`, `role` (theirs), `with` (`"player"`), `details` (must contain), `not_followed_by` (no event of that kind links back, e.g. a dispute nobody settled).
- Memory dimensions are written like any other: `"when": {"letter_feeling": "insulted"}`. Samples: `got_gift_from_player`, `letter_feeling`, `unsettled_dispute` (rename or replace).
- `actions` may be `{"invite_to_cult": {"remember": "cult_invitation"}}`: picking it is remembered by both as that kind of [event](../villagers/README.md#memories-and-key-events). Other replies only go in line history.
- Each save keeps what every villager has said (the last 20 lines, plus lifetime counts), so cooldowns and once-only lines hold across reloads and departures; the first conversation is remembered as `met`.

## Targets
`{"targets": [{"context": "greeting", "speaker": "personality:<id>", "min_selectable": 6, "min_specific": 2, "gate": false}]}`: `speaker` defaults to any; `gate: true` makes the command fail when unmet.
