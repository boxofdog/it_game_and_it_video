# Villager data

Who the villagers are, and how each save remembers them. Design: [villager continuity](../../docs/DESIGN.md#villager-continuity-and-housing).

## Two halves
- **Authored** (`villagers.json`, read-only, shipped with the game): ids, names, species, personalities, colours, models. Also the one list of species and personalities; [dialogue](../dialogue/README.md) reads its speakers from here.
- **Per save** ([VillagerState](../../scripts/villagers/villager_state.gd)): what has happened to each villager in that game. Saves store only this, keyed by id, so content updates (renames, new villagers, new models) don't break old saves.

## Adding a villager
Add an entry to `villagers` in `villagers.json`:
```json
{"id": "villager_6", "name": "Raccoon B", "species": "raccoon", "personality": "personality_b",
 "colors": {"body": "#7d7f86", "accent": "#2e2b2c"}, "visual": "res://assets/models/villager_template/villager_template.glb"}
```
- `id`: permanent and unique: lower case, digits, `_`. Never rename or reuse one; saves and dialogue (`villager:<id>`) point at it. Everything else can change freely.
- `species` and `personality` must be listed at the top of the file; add new ones there. Any number of villagers can share a species.
- `colors`: named hex colours (placeholder; not yet applied to the model). `visual`: the model. `notes`: free text.
- New fields (preferences, schedules) are added to `VILLAGER_KEYS` in the [catalog](../../scripts/villagers/villager_catalog.gd) along with their checks.

Check it: `godot --headless --path . -s res://tools/villagers.gd` lists the catalog and any errors (exit 1 on errors); add `-- --slot <name>` to inspect a save in `user://saves/`.

## Using villagers from game code
Through the `GameState` autoload ([source](../../scripts/save/game_state.gd)):
- `GameState.villagers.introduce(id)`: the one record for that villager in this save, created the first time. Every system that brings a villager in (meeting, recruiting, inviting back) calls this; never build records yourself.
- Read with `record`, `view` (everything needed to build their body), `relationship`, `memories`, `event`, `property`. They return copies.
- Change with `arrive`, `depart`, `set_cult`, `set_condition`, `set_override` (a rename or new model in this save), `add_property`, `set_building`, `set_interior`, `assign_home`, `set_relationship`, `record_event`, `remember`, `set_memory_note`.
- Entities are `"player"` and `"villager:<id>"`. Relationships are directional named values (`set_relationship(a, b, "affinity", 40)`), with no rules attached yet.
- Bodies in the world are disposable: build them from `view(id)` and keep only the id on the node. A villager exists fully with no body, so offscreen systems can work on `GameState.villagers` directly.
- Housing never depends on when or how a villager arrived (`can_house`); departing frees their home and keeps everything else.

## Memories and key events
Anything a villager might remember (a letter, a gift, a dispute, a settlement) is an **event**: recorded once, never edited, remembered by each participant. New systems need no format change, only a kind name:
```gdscript
var e := GameState.villagers.record_event("dispute_settled",
	{"player": "mediator", "villager:villager_1": "satisfied", "villager:villager_4": "settled_against"},
	day, {"how": "separation"}, {"settles": "event:" + dispute_id})
GameState.villagers.set_memory_note("villager:villager_4", e, "feeling", "resentful")
```
- **Participants** `{ref: role}`: who was involved and how (sender/recipient, giver/receiver, mediator).
- **Links** `{name: ref}`: what it's about. `event:`, `villager:` and `property:` refs are checked; future types (`item:pinecone`, `letter:letter_7`) are kept as written until their system exists. A later turn (a settlement, a reply, a broken promise) is a new event linking back, so history is never overwritten.
- **Details**: the event's own facts as plain data (a letter's text, the reason for a dispute).
- **Notes**: one person's take on their memory (`feeling`, `kept`, `heard_from`, `significance`). Others can remember an event they weren't part of with `remember` (overheard, gossip).
- Find things with `find_events({"kind", "involving", "role", "linked_to"})` and `memories(who, kind)`. Dialogue reads memories through [registry dimensions](../dialogue/README.md#state-from-the-save), so lines can depend on them.
- Kinds in use: `arrived` (role `arrival`), `departed` (`leaver`), `met` (player and villager, first conversation), `cult_invitation` (`chooser`, `addressed`; details `entry`, `choice`, `outcome`). Systems that add kinds list them and their roles and links here. Letter, gift and dispute shapes appear in the tests as examples only (proposal, awaiting owner review).

## Saves
`GameState.save_slot(name)` / `load_slot(name)` write and read `user://saves/<name>.json` ([format](../../scripts/save/save_file.gd)): versioned, atomically written, validated on load (every reference must resolve, or the save is refused, never half-loaded). Records of villagers removed from content are kept with a warning. Changing the format: bump `SaveFile.VERSION` and add a migration step. Tests: [test_villagers](../../tests/test_villagers.gd).
