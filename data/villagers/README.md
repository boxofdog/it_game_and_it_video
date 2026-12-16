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
- Change with `arrive`, `depart`, `set_cult`, `set_condition`, `set_override` (a rename or new model in this save), `add_property`, `set_building`, `set_interior`, `assign_home`, `set_relationship`, `record_event`, `remember`.
- Entities are `"player"` and `"villager:<id>"`. Relationships are directional named values (`set_relationship(a, b, "affinity", 40)`), with no rules attached yet.
- Bodies in the world are disposable: build them from `view(id)` and keep only the id on the node. A villager exists fully with no body, so offscreen systems can work on `GameState.villagers` directly.
- Housing never depends on when or how a villager arrived (`can_house`); departing frees their home and keeps everything else.

## Saves
`GameState.save_slot(name)` / `load_slot(name)` write and read `user://saves/<name>.json` ([format](../../scripts/save/save_file.gd)): versioned, atomically written, validated on load (every reference must resolve, or the save is refused, never half-loaded). Records of villagers removed from content are kept with a warning. Changing the format: bump `SaveFile.VERSION` and add a migration step. Tests: [test_villagers](../../tests/test_villagers.gd).
