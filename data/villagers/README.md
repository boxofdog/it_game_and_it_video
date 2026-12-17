# Villager data

<!-- mirror:continuity -->
<a id="shared-continuity"></a>

> - One identity per save survives changes of residence, appearance, condition and cult membership.
> - Moving away, returning and reloading preserve relationships and shared memories, including friendships, grudges and reasons for departure.
> - Any resident can attain their ideal home. Allow moving, upgrading, replacing and refurnishing an occupied house regardless of arrival order.

<!-- links -->
[Source · docs/DESIGN.md](../../docs/DESIGN.md#shared-continuity) · [data/villagers/README.md](README.md#shared-continuity)
<!-- /shared -->

## Two halves
- **Authored** (`villagers.json`, read-only, shipped with the game): ids, names, species, personalities, colours, models. Also the one list of species and personalities; [dialogue](../dialogue/README.md) reads its speakers from here.
- **Per save** ([VillagerState](../../scripts/villagers/villager_state.gd)): what has happened to each villager in that game. The villager section stores changes by ID so renamed villagers and replacement models retain their history.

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

- Always call `GameState.villagers.introduce(id)` for a meeting, recruitment or return. It reuses the same record.
- Build a disposable body from `view(id)`. Keep only its ID on the node so [state](../../scripts/villagers/villager_state.gd) can evolve offscreen.
- Reads return copies. Use state methods for changes. Relationship values have direction, as in `set_relationship(a, b, "affinity", 40)`.
- Departure releases the house.

## Memories and key events
Record an immutable event once. Participants remember it automatically. A settlement links to the original dispute.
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
- Query with `find_events` or `memories`. [Dialogue dimensions](../dialogue/README.md#state-from-the-save) can filter events and read notes.
- Check [residency events](../../scripts/villagers/villager_state.gd) and [dialogue events](../../scripts/dialogue/villager_dialogue.gd) for roles. Letter, gift and dispute examples are provisional.

## Saves

Use [GameState](../../scripts/save/game_state.gd) to save or load a full slot. A missing catalog entry retains its saved record with a warning. See [SaveFile](../../scripts/save/save_file.gd) for migration rules and [round-trip tests](../../tests/test_villagers.gd).
