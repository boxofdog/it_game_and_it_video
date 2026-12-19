class_name VillagerState
extends RefCounted
## One save's villagers: everything that happens to them, apart from who they
## are (VillagerCatalog). Each save has its own VillagerState; nothing here is
## shared between saves or tied to a scene node, so a villager exists fully
## with no body in the world.
##
## Everything refers to things by stable id, never by node, name or position:
##   villager ids from the catalog; event ids "event_<n>"; property ids
##   "property_<n>"; and refs, "<type>:<id>" or "player", for pointing at
##   anything: "villager:<id>", "event:<id>", "property:<id>", and types from
##   future systems ("item:pinecone", "letter:letter_7"), which pass through
##   unchecked until their system exists.
##
## - A record per villager, created the first time any system introduces them
##   and never deleted: residency, home, cult and condition are just fields on
##   it, so leaving, moving, changing shape or joining the cult keep the same
##   individual.
## - Relationships: directional (from -> to) named values between any two
##   entities, stored apart from residency so departure never touches them.
##   What the values mean is up to future systems.
## - Events: things that happened, never edited afterwards (a later turn, like
##   a dispute settled, is a new event linking back). Each has a kind (any
##   name; see data/villagers/README.md for the ones in use), participants
##   with roles, named links to other things, and free details. Each
##   participant remembers it; a memory is {"event": id} plus that person's
##   own notes about it (how they felt, whether they kept the letter).
## - Properties: homes, with their building and interior, kept apart from who
##   lives there (a villager's record names their home).
## - Lines: which dialogue entries each villager has said (recent ones in
##   order, for cooldowns; lifetime counts, for once-only lines). Ordinary
##   chatter; anything that matters is an event. See VillagerDialogue.
##
## Read with the getters (they return copies); change through the methods, so
## references always stay valid. Save format: to_dict() / from_dict().

const PLAYER := "player"
const VILLAGER_PREFIX := "villager:"
const RESIDENCY := ["resident", "away"]
const OVERRIDES := ["name", "visual", "colors"]
const SECTIONS := ["records", "relationships", "events", "memories", "properties", "lines"]
## How many recent lines per villager a save keeps (the longest cooldown).
const RECENT_LINES := 20
## Ref types this state can check; others belong to future systems.
const KNOWN_REF_TYPES := ["villager", "event", "property"]
const KIND_PATTERN := "^[a-z][a-z0-9_.]*$"

var catalog: VillagerCatalog
var _records := {}        # villager id -> {residency, home, cult, condition, overrides}
var _relationships := {}  # from ref -> to ref -> {name: value}
var _events := {}         # event id -> {kind, day, participants {ref: role}, links {name: ref}, details}
var _memories := {}       # entity ref -> [{event, notes}]
var _properties := {}     # property id -> {building, interior}
var _lines := {}          # villager id -> {recent [entry ids], uses {entry id: count}}


func _init(cat: VillagerCatalog) -> void:
	catalog = cat


static func ref(villager_id: String) -> String:
	return VILLAGER_PREFIX + villager_id


# --- Identity -----------------------------------------------------------------

## The one record for this villager in this save: the existing one, or a new
## one the first time they're introduced. Every system that brings a villager
## in calls this, so nobody is ever duplicated. {} if the id isn't authored.
func introduce(id: String) -> Dictionary:
	if not _records.has(id):
		if not catalog.has(id):
			push_error("VillagerState: no authored villager \"%s\"" % id)
			return {}
		_records[id] = {"residency": "away", "home": "", "cult": "nonmember", "condition": "normal", "overrides": {}}
	return record(id)


func has(id: String) -> bool:
	return _records.has(id)


## A copy of the record, or {} if they haven't been introduced in this save.
func record(id: String) -> Dictionary:
	return _records.get(id, {}).duplicate(true)


func ids() -> Array:
	var out := _records.keys()
	out.sort()
	return out


## Everything needed to build (or rebuild) a body for them: the authored
## definition with this save's changes applied. Bodies are disposable.
func view(id: String) -> Dictionary:
	if not _records.has(id):
		return {}
	var v := catalog.get_def(id)
	v.id = id
	var r: Dictionary = _records[id]
	for k in r.overrides:
		v[k] = r.overrides[k]
	for k in ["residency", "home", "cult", "condition"]:
		v[k] = r[k]
	return v


# --- Changing a villager --------------------------------------------------------

## Moves into the village (first time or coming back); remembered as an event.
func arrive(id: String, day := 0) -> void:
	if introduce(id).is_empty():
		return
	_records[id].residency = "resident"
	record_event("arrived", {ref(id): "arrival"}, day)


## Leaves the village. Their home is freed; who they are, what they remember
## and how everyone feels about them stay exactly as they were.
func depart(id: String, day := 0) -> void:
	if not _check_record(id):
		return
	_records[id].residency = "away"
	_records[id].home = ""
	record_event("departed", {ref(id): "leaver"}, day)


func set_cult(id: String, value: String) -> void:
	if _check_record(id) and _check_text(value, "cult"):
		_records[id].cult = value


func set_condition(id: String, value: String) -> void:
	if _check_record(id) and _check_text(value, "condition"):
		_records[id].condition = value


## This save's change to an authored look or name (a transformation, a
## rename): one of OVERRIDES. null clears it back to the authored value.
func set_override(id: String, key: String, value: Variant) -> void:
	if not _check_record(id):
		return
	if not key in OVERRIDES:
		push_error("VillagerState: can't override \"%s\"" % key)
		return
	if value == null:
		_records[id].overrides.erase(key)
	else:
		_records[id].overrides[key] = value


# --- Housing --------------------------------------------------------------------

## A new home with this building; returns its id.
func add_property(building: String) -> String:
	var id := _new_id("property_", _properties)
	_properties[id] = {"building": building, "interior": {}}
	return id


func property(id: String) -> Dictionary:
	return _properties.get(id, {}).duplicate(true)


func property_ids() -> Array:
	var out := _properties.keys()
	out.sort()
	return out


## Upgrade or replace the building. Whoever lives there stays.
func set_building(property_id: String, building: String) -> void:
	if _properties.has(property_id) and _check_text(building, "building"):
		_properties[property_id].building = building


func set_interior(property_id: String, interior: Dictionary) -> void:
	if _properties.has(property_id):
		_properties[property_id].interior = interior.duplicate(true)


## Whether this villager may live in this property. Deliberately depends on
## nothing about when or how they arrived or where they lived before: a first
## arrival has every option a late one has. Future rules (an occupancy limit)
## go here, never keyed on arrival history.
func can_house(id: String, property_id: String) -> bool:
	return _records.has(id) and _properties.has(property_id)


## Moves them into a property ("" for no home).
func assign_home(id: String, property_id: String) -> void:
	if property_id != "" and not can_house(id, property_id):
		push_error("VillagerState: can't house \"%s\" in \"%s\"" % [id, property_id])
		return
	if _check_record(id):
		_records[id].home = property_id


func occupants(property_id: String) -> Array:
	return ids().filter(func(id): return _records[id].home == property_id)


# --- Relationships and memories -------------------------------------------------

## One named value of how `from` regards `to` (directional: the reverse is a
## separate relationship). Both must already exist in this save.
func set_relationship(from: String, to: String, key: String, value: Variant) -> void:
	if not (_check_entity(from) and _check_entity(to)) or from == to or not _is_scalar(value):
		push_error("VillagerState: bad relationship %s -> %s (%s)" % [from, to, key])
		return
	if not _relationships.has(from):
		_relationships[from] = {}
	if not _relationships[from].has(to):
		_relationships[from][to] = {}
	_relationships[from][to][key] = value


## How `from` regards `to`: {name: value}, empty if they've no history.
func relationship(from: String, to: String) -> Dictionary:
	return _relationships.get(from, {}).get(to, {}).duplicate(true)


## Records something that happened and returns its id ("" if refused).
## `participants`: {entity ref: role}, e.g. {"player": "sender",
## "villager:villager_1": "recipient"} (an Array means no particular roles);
## each remembers it. `links`: {name: ref} to other things, e.g.
## {"settles": "event:event_3", "item": "item:pinecone"}. `details`: any
## JSON-safe data (a letter's text). Kinds and roles are free names; keep the
## ones in use listed in data/villagers/README.md.
func record_event(kind: String, participants: Variant, day := 0, details := {}, links := {}) -> String:
	var roles := {}
	if participants is Array:
		for who in participants:
			roles[who] = ""
	elif participants is Dictionary:
		roles = participants.duplicate()
	var e := {"kind": kind, "day": day, "participants": roles, "links": links.duplicate(), "details": details.duplicate(true)}
	var problems := _event_problems("new event", e)
	if not problems.is_empty():
		push_error("VillagerState: %s" % problems)
		return ""
	var id := _new_id("event_", _events)
	_events[id] = e
	for who in roles:
		remember(who, id)
	return id


## Gives someone a memory of an event (a witness, hearing about it, finding
## the letter later). Remembering twice keeps the one memory.
func remember(who: String, event_id: String) -> void:
	if not _check_entity(who) or not _events.has(event_id):
		push_error("VillagerState: %s can't remember %s" % [who, event_id])
		return
	if not _memories.has(who):
		_memories[who] = []
	if _memory(who, event_id).is_empty():
		_memories[who].append({"event": event_id, "notes": {}})


## Notes one person keeps on a memory: their own take, not the event's facts
## ("feeling": "insulted", "kept": true, "significance": 3). null clears one.
func set_memory_note(who: String, event_id: String, key: String, value: Variant) -> void:
	var m := _memory(who, event_id)
	if m.is_empty() or not _json_safe(value):
		push_error("VillagerState: no memory of %s for %s, or bad note" % [event_id, who])
		return
	if value == null:
		m.notes.erase(key)
	else:
		m.notes[key] = value


## What someone remembers, oldest first, optionally only one kind of event.
func memories(who: String, kind := "") -> Array:
	return _memories.get(who, []).filter(func(m): return kind == "" or _events[m.event].kind == kind).duplicate(true)


func memory(who: String, event_id: String) -> Dictionary:
	return _memory(who, event_id).duplicate(true)


func event(id: String) -> Dictionary:
	return _events.get(id, {}).duplicate(true)


## Event ids matching every filter given: kind, `involving` (an entity ref),
## `role` (of `involving`, or of anyone), `linked_to` (a ref one of its links
## points at). E.g. find_events({"kind": "gift", "involving": "villager:villager_2",
## "role": "receiver"}), or find_events({"linked_to": "event:event_3"}) for
## what followed an event.
func find_events(filter: Dictionary) -> Array:
	var out := []
	for id in _event_ids():
		var e: Dictionary = _events[id]
		if filter.has("kind") and e.kind != filter.kind:
			continue
		if filter.has("involving") and not e.participants.has(filter.involving):
			continue
		if filter.has("role"):
			var roles: Array = [e.participants.get(filter.involving)] if filter.has("involving") else e.participants.values()
			if not filter.role in roles:
				continue
		if filter.has("linked_to") and not filter.linked_to in e.links.values():
			continue
		out.append(id)
	return out


# --- Dialogue history ----------------------------------------------------------

## Notes that this villager said a dialogue entry (by its stable id).
func note_line_said(id: String, entry_id: String) -> void:
	if not _check_record(id) or entry_id == "":
		return
	if not _lines.has(id):
		_lines[id] = {"recent": [], "uses": {}}
	var h: Dictionary = _lines[id]
	h.recent.append(entry_id)
	if h.recent.size() > RECENT_LINES:
		h.recent = h.recent.slice(h.recent.size() - RECENT_LINES)
	h.uses[entry_id] = int(h.uses.get(entry_id, 0)) + 1


## {"recent": [entry ids, oldest first], "uses": {entry id: times said}}.
## Entry ids that dialogue no longer has are harmless and kept.
func line_history(id: String) -> Dictionary:
	return _lines.get(id, {"recent": [], "uses": {}}).duplicate(true)


# --- Saving ---------------------------------------------------------------------

## Plain JSON-safe data for the save file.
func to_dict() -> Dictionary:
	return {"records": _records.duplicate(true), "relationships": _relationships.duplicate(true),
		"events": _events.duplicate(true), "memories": _memories.duplicate(true),
		"properties": _properties.duplicate(true), "lines": _lines.duplicate(true)}


## Rebuilds a save's villagers, or returns null and lists what's wrong in
## `errors` (a broken save is never half-loaded). Records of villagers the
## catalog no longer has are kept untouched and listed in `warnings`, so a
## content update never loses anyone's history.
static func from_dict(cat: VillagerCatalog, data: Dictionary, errors: Array, warnings := []) -> VillagerState:
	var s := VillagerState.new(cat)
	var start := errors.size()
	for section in SECTIONS:
		if not data.get(section, {}) is Dictionary:
			errors.append("villagers.%s: expected an object" % section)
			return null
	for id in data.get("records", {}):
		var raw: Variant = data.records[id]
		if not VillagerCatalog.valid_id(id) or not raw is Dictionary:
			errors.append("villager record \"%s\": bad id or data" % id)
			continue
		s._records[id] = {"residency": String(raw.get("residency", "away")), "home": String(raw.get("home", "")),
			"cult": String(raw.get("cult", "nonmember")), "condition": String(raw.get("condition", "normal")),
			"overrides": raw.get("overrides", {}) if raw.get("overrides", {}) is Dictionary else {}}
		if not cat.has(id):
			warnings.append("villager record \"%s\": no longer authored; kept as it was" % id)
	for id in data.get("properties", {}):
		var raw: Variant = data.properties[id]
		if raw is Dictionary:
			s._properties[id] = {"building": String(raw.get("building", "")), "interior": raw.get("interior", {})}
	for id in data.get("events", {}):
		var raw: Variant = data.events[id]
		if raw is Dictionary and raw.get("participants") is Dictionary and raw.get("links", {}) is Dictionary:
			s._events[id] = {"kind": String(raw.get("kind", "")), "day": int(raw.get("day", 0)),
				"participants": raw.participants, "links": raw.get("links", {}), "details": raw.get("details", {})}
		else:
			errors.append("event \"%s\": bad data" % id)
	for who in data.get("relationships", {}):
		var to_all: Variant = data.relationships[who]
		if to_all is Dictionary and to_all.values().all(func(v): return v is Dictionary):
			s._relationships[who] = to_all.duplicate(true)
		else:
			errors.append("relationships of \"%s\": bad data" % who)
	for who in data.get("memories", {}):
		var list: Variant = data.memories[who]
		if list is Array and list.all(func(m): return m is Dictionary and m.get("event") is String and m.get("notes", {}) is Dictionary):
			s._memories[who] = list.map(func(m): return {"event": m.event, "notes": m.get("notes", {})})
		else:
			errors.append("memories of \"%s\": bad data" % who)
	for id in data.get("lines", {}):
		var h: Variant = data.lines[id]
		if h is Dictionary and h.get("recent", []) is Array and h.get("uses", {}) is Dictionary:
			s._lines[id] = {"recent": h.get("recent", []).map(func(x): return String(x)), "uses": {}}
			for e in h.get("uses", {}):
				s._lines[id].uses[e] = int(h.uses[e])
		else:
			errors.append("lines of \"%s\": bad data" % id)
	errors.append_array(s.validate())
	return s if errors.size() == start else null


## Referential integrity: every id points at something that exists.
func validate() -> Array:
	var out := []
	for id in _records:
		var r: Dictionary = _records[id]
		if not r.residency in RESIDENCY:
			out.append("villager \"%s\": residency must be one of %s" % [id, RESIDENCY])
		if r.home != "" and not _properties.has(r.home):
			out.append("villager \"%s\": home \"%s\" doesn't exist" % [id, r.home])
		if r.cult == "" or r.condition == "":
			out.append("villager \"%s\": cult and condition can't be empty" % id)
		for k in r.overrides:
			if not k in OVERRIDES:
				out.append("villager \"%s\": unknown override \"%s\"" % [id, k])
	for id in _properties:
		if _properties[id].building == "" or not _properties[id].interior is Dictionary:
			out.append("property \"%s\": needs a building and an interior object" % id)
	for id in _events:
		out.append_array(_event_problems("event \"%s\"" % id, _events[id], id))
	for who in _relationships:
		if not _entity_exists(who):
			out.append("relationships: unknown entity \"%s\"" % who)
		for to in _relationships[who]:
			if not _entity_exists(to) or to == who:
				out.append("relationship %s -> %s: unknown or self" % [who, to])
			for k in _relationships[who][to]:
				if not _is_scalar(_relationships[who][to][k]):
					out.append("relationship %s -> %s: \"%s\" must be a number, text or true/false" % [who, to, k])
	for who in _memories:
		if not _entity_exists(who):
			out.append("memories: unknown entity \"%s\"" % who)
		var seen := {}
		for m in _memories[who]:
			if not _events.has(m.event) or seen.has(m.event):
				out.append("memory of %s: event \"%s\" missing or repeated" % [who, m.event])
			if not _json_safe(m.notes):
				out.append("memory of %s: notes on \"%s\" must be plain data" % [who, m.event])
			seen[m.event] = true
	for id in _lines:
		if not _records.has(id):
			out.append("lines: \"%s\" hasn't been introduced" % id)
	return out


# --- Internals ------------------------------------------------------------------

static var _kind_re: RegEx


func _event_problems(where: String, e: Dictionary, self_id := "") -> Array:
	var out := []
	if _kind_re == null:
		_kind_re = RegEx.create_from_string(KIND_PATTERN)
	if not e.kind is String or _kind_re.search(e.kind) == null:
		out.append("%s: kind \"%s\" must be a lower-case name" % [where, e.kind])
	if not e.participants is Dictionary or e.participants.is_empty():
		out.append("%s: needs participants" % where)
		return out
	for p in e.participants:
		if not _entity_exists(p):
			out.append("%s: unknown participant \"%s\"" % [where, p])
		if not e.participants[p] is String:
			out.append("%s: role of \"%s\" must be text" % [where, p])
	for name in e.links:
		var target: Variant = e.links[name]
		if not _ref_resolves(target) or target == "event:" + self_id:
			out.append("%s: link \"%s\" points at nothing (%s)" % [where, name, target])
	if not _json_safe(e.details):
		out.append("%s: details must be plain data" % where)
	return out


## Whether a ref points at something. Future systems' types ("item:...") are
## taken on trust as long as they're well formed.
func _ref_resolves(r: Variant) -> bool:
	if not r is String:
		return false
	if r == PLAYER:
		return true
	var parts: PackedStringArray = r.split(":")
	if parts.size() != 2 or not VillagerCatalog.valid_id(parts[0]) or parts[1] == "":
		return false
	match parts[0]:
		"villager": return _records.has(parts[1])
		"event": return _events.has(parts[1])
		"property": return _properties.has(parts[1])
	return true


func _memory(who: String, event_id: String) -> Dictionary:
	for m in _memories.get(who, []):
		if m.event == event_id:
			return m
	return {}


## Events in the order they happened (ids are numbered as they're recorded).
func _event_ids() -> Array:
	var out := _events.keys()
	out.sort_custom(func(a, b): return a.trim_prefix("event_").to_int() < b.trim_prefix("event_").to_int())
	return out


## Plain JSON data only (no objects or nodes), so it saves and loads intact.
static func _json_safe(v: Variant) -> bool:
	if v is Dictionary:
		return v.keys().all(func(k): return k is String) and v.values().all(_json_safe)
	if v is Array:
		return v.all(_json_safe)
	return v == null or _is_scalar(v)

func _entity_exists(who: Variant) -> bool:
	return who is String and (who == PLAYER or (who.begins_with(VILLAGER_PREFIX) and _records.has(who.trim_prefix(VILLAGER_PREFIX))))


func _check_entity(who: Variant) -> bool:
	if _entity_exists(who):
		return true
	push_error("VillagerState: unknown entity \"%s\" (introduce villagers first)" % who)
	return false


func _check_record(id: String) -> bool:
	if _records.has(id):
		return true
	push_error("VillagerState: \"%s\" hasn't been introduced in this save" % id)
	return false


func _check_text(value: String, what: String) -> bool:
	if value.strip_edges() != "":
		return true
	push_error("VillagerState: %s can't be empty" % what)
	return false


static func _is_scalar(v: Variant) -> bool:
	return v is int or v is float or v is String or v is bool


static func _new_id(prefix: String, taken: Dictionary) -> String:
	var n := taken.size() + 1
	while taken.has(prefix + str(n)):
		n += 1
	return prefix + str(n)
