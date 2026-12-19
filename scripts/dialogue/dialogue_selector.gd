class_name DialogueSelector
extends RefCounted
## Picks what a villager says. The single selection policy used by both the
## game and the coverage auditor:
##  1. Candidates: entries for this context whose speaker matches the villager
##     and whose conditions are TRUE for the current state.
##  2. Drop entries blocked by their repeat limits (cooldown / max_uses).
##  3. Keep only the highest priority among what is left.
##  4. Pick one at random, weighted by weight.


static func speaker_matches(entry: Dictionary, profile: Dictionary) -> bool:
	match entry.speaker.scope:
		"shared": return true
		"personality": return entry.speaker.id == profile.personality
		"species": return entry.speaker.id == profile.species
		"villager": return entry.speaker.id == profile.villager
	return false


static func is_eligible(entry: Dictionary, profile: Dictionary, context: String, state: Dictionary) -> bool:
	return entry.context == context and speaker_matches(entry, profile) and DialogueConditions.matches(entry.when, state)


static func eligible(db: DialogueDatabase, profile: Dictionary, context: String, state: Dictionary) -> Array:
	return db.entries.filter(func(e): return is_eligible(e, profile, context, state))


## history: entry ids said before, oldest first. uses (optional): lifetime
## counts per entry id, for when history only holds the recent ones (saves).
static func blocked_by_history(entry: Dictionary, history: Array, uses: Dictionary = {}) -> bool:
	var max_uses := int(entry.repeat.get("max_uses", 0))
	var used := int(uses[entry.id]) if uses.has(entry.id) else history.count(entry.id)
	if max_uses > 0 and used >= max_uses:
		return true
	var cooldown := int(entry.repeat.get("cooldown", 0))
	return cooldown > 0 and history.slice(maxi(history.size() - cooldown, 0)).has(entry.id)


static func top_tier(candidates: Array) -> Array:
	if candidates.is_empty():
		return []
	var best: float = -INF
	var out := []
	for e in candidates:
		if e.priority > best:
			best = e.priority
			out.clear()
			out.append(e)
		elif e.priority == best:
			out.append(e)
	return out


## The entries that could be said right now (before the weighted roll).
static func candidates(db: DialogueDatabase, profile: Dictionary, context: String, state: Dictionary, history: Array = [], uses: Dictionary = {}) -> Array:
	return top_tier(eligible(db, profile, context, state).filter(func(e): return not blocked_by_history(e, history, uses)))


## Returns the chosen entry, or {} when nothing can be said.
static func pick(db: DialogueDatabase, profile: Dictionary, context: String, state: Dictionary, history: Array, rng: RandomNumberGenerator, uses: Dictionary = {}) -> Dictionary:
	var pool := candidates(db, profile, context, state, history, uses)
	if pool.is_empty():
		return {}
	var total := 0.0
	for e in pool:
		total += e.weight
	var roll := rng.randf() * total
	for e in pool:
		roll -= e.weight
		if roll <= 0.0:
			return e
	return pool[-1]


## Choices on an entry the player can pick in this state.
static func available_choices(entry: Dictionary, state: Dictionary) -> Array:
	return entry.choices.filter(func(c): return DialogueConditions.matches(c.when, state))
