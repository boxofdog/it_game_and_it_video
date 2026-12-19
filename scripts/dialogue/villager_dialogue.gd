class_name VillagerDialogue
extends RefCounted
## Dialogue meets a save: what a villager says, given who they are and what
## they remember. The game's conversation UI calls pick() and choose(); the
## coverage auditor never needs this, because it tries every state instead.
##
## - state(): each registry dimension with a "from" is read from the save
##   (their record, how they regard the player, their memories); the rest
##   (season, time of day, the gift just given) come from `extra`, which also
##   overrides anything, for testing.
## - pick(): chooses a line with DialogueSelector (the one selection policy)
##   using the villager's saved line history, then notes it said. The first
##   conversation is remembered as a "met" event with the player.
## - choose(): the player picks a reply; if its outcome is marked
##   {"remember": kind} in the registry's actions, both remember it as an
##   event of that kind. Returns the entry that follows ({} for the end).

const PLAYER := VillagerState.PLAYER


## The villager as dialogue sees them (personality, species, id), or {}.
static func profile(db: DialogueDatabase, id: String) -> Dictionary:
	for p in db.profiles:
		if p.villager == id:
			return p
	return {}


static func state(db: DialogueDatabase, villagers: VillagerState, id: String, extra := {}) -> Dictionary:
	var out := {}
	var me := VillagerState.ref(id)
	var rec := villagers.record(id)
	if not rec.is_empty():
		for name in db.dims:
			var src: Variant = db.dims[name].get("from")
			if not src is Dictionary:
				continue
			var value: Variant = null
			if src.has("record"):
				value = rec.get(src.record)
			elif src.has("relationship"):
				value = villagers.relationship(me, PLAYER).get(src.relationship)
			elif src.has("memory"):
				var found := memory_events(villagers, me, src.memory)
				if not src.has("note"):
					value = not found.is_empty()
				else:
					for i in range(found.size() - 1, -1, -1):  # the latest one with that note
						var notes: Dictionary = villagers.memory(me, found[i]).notes
						if notes.has(src.note):
							value = notes[src.note]
							break
			if value == null:
				value = src.get("default")
			if value != null:
				out[name] = value  # still null: missing, so no condition on it matches
	out.merge(extra, true)
	return out


## Event ids this person remembers that pass a memory filter (see
## DialogueDatabase._check_source), oldest first.
static func memory_events(villagers: VillagerState, who: String, f: Dictionary) -> Array:
	var out := []
	for m in villagers.memories(who, String(f.get("kind", ""))):
		var e := villagers.event(m.event)
		if f.has("role") and e.participants.get(who) != f.role:
			continue
		if f.has("with") and not e.participants.has(f.with):
			continue
		if f.has("details") and not f.details.keys().all(func(k): return e.details.get(k) == f.details[k]):
			continue
		if f.has("not_followed_by") and not villagers.find_events({"kind": f.not_followed_by, "linked_to": "event:" + m.event}).is_empty():
			continue
		out.append(m.event)
	return out


## What the villager says now in this context, or {} if nothing fits.
static func pick(db: DialogueDatabase, villagers: VillagerState, id: String, context: String,
		rng: RandomNumberGenerator, extra := {}, day := 0) -> Dictionary:
	var who := profile(db, id)
	if who.is_empty() or villagers.introduce(id).is_empty():
		push_error("VillagerDialogue: no villager \"%s\"" % id)
		return {}
	var h := villagers.line_history(id)
	var entry := DialogueSelector.pick(db, who, context, state(db, villagers, id, extra), h.recent, rng, h.uses)
	if not entry.is_empty():
		villagers.note_line_said(id, entry.id)
	var me := VillagerState.ref(id)
	if memory_events(villagers, me, {"kind": "met", "with": PLAYER}).is_empty():
		villagers.record_event("met", {PLAYER: "", me: ""}, day)
	return entry


## The player picks `choice_id` on `entry`. Returns the next entry ({} at the end).
static func choose(db: DialogueDatabase, villagers: VillagerState, id: String, entry: Dictionary,
		choice_id: String, extra := {}, day := 0) -> Dictionary:
	var st := state(db, villagers, id, extra)
	var open := DialogueSelector.available_choices(entry, st)
	var picked: Array = open.filter(func(c): return c.id == choice_id)
	if picked.is_empty():
		push_error("VillagerDialogue: choice \"%s\" isn't open on %s" % [choice_id, entry.get("id", "?")])
		return {}
	var c: Dictionary = picked[0]
	var kind := db.action_memory(c.outcome)
	if kind != "":
		villagers.record_event(kind, {PLAYER: "chooser", VillagerState.ref(id): "addressed"}, day,
			{"entry": entry.id, "choice": c.id, "outcome": c.outcome})
		st = state(db, villagers, id, extra)
	var next: Dictionary = db.by_id.get(c.next, {})
	if not next.is_empty() and not DialogueConditions.matches(next.when, st):
		next = {}  # its conditions don't hold (the coverage report flags these)
	if not next.is_empty():
		villagers.note_line_said(id, next.id)
	return next
