class_name DialogueDatabase
extends RefCounted
## Loads and validates dialogue data: the state registry, entries, coverage
## targets and repetition scenarios. Shared by the game and the coverage
## auditor. File formats: data/dialogue/README.md.

const ENTRY_KEYS := ["id", "speaker", "context", "when", "priority", "weight", "repeat", "text", "lines", "choices", "notes"]
const CHOICE_KEYS := ["id", "text", "when", "outcome", "next"]
const SCOPES := ["personality", "species", "villager"]
const SCOPE_RANK := {"shared": 0, "personality": 1, "species": 2, "villager": 3}
## Where a dimension's value comes from in a save ("from"), read by
## VillagerDialogue. Dimensions without one are supplied by the caller
## (season, time of day, the gift just given).
const SOURCE_KEYS := ["record", "relationship", "memory", "note", "default"]
const MEMORY_KEYS := ["kind", "role", "with", "details", "not_followed_by"]
const RECORD_FIELDS := ["residency", "cult", "condition"]

var registry: Dictionary = {}
## dimension name -> definition (with "step" filled in for numbers)
var dims: Dictionary = {}
var contexts: Dictionary = {}
## Each entry: id, speaker {scope, id}, context ("" for follow-up nodes), when,
## priority, weight, repeat, lines, text_key, words, templated, state_dims,
## choices [{id, text, when, outcome, next}], source
var entries: Array = []
var by_id: Dictionary = {}
## Speaker profiles: {id, personality, species, villager}
var profiles: Array = []
## Normalized exclusion/unknown rules: {when, reason}
var exclusions: Array = []
var unknowns: Array = []
var targets: Array = []
var scenarios: Array = []
## Structural problems (bad data): the auditor exits non-zero when any exist.
var errors: Array = []


## Load from a folder: registry.json, optional targets.json and
## scenarios.json, and every .json under entries/. Speakers (personalities,
## species, villagers) come from the villager catalog unless the registry
## names its own.
static func load_dir(dir: String, villagers_path := VillagerCatalog.PATH) -> DialogueDatabase:
	var errs := []
	var registry_data: Variant = _read_json(dir.path_join("registry.json"), errs)
	if registry_data is Dictionary and not registry_data.has("speakers"):
		var cat := VillagerCatalog.load_file(villagers_path)
		errs.append_array(cat.errors.map(func(e): return "villagers: " + e))
		registry_data["speakers"] = cat.dialogue_speakers()
	var targets_data: Variant = _read_json(dir.path_join("targets.json"), errs, true)
	var scenarios_data: Variant = _read_json(dir.path_join("scenarios.json"), errs, true)
	var files := {}
	for path in _json_files(dir.path_join("entries")):
		files[path.trim_prefix(dir + "/")] = _read_json(path, errs)
	var db := from_data(registry_data if registry_data is Dictionary else {}, files, targets_data, scenarios_data)
	db.errors = errs + db.errors
	return db


## Build from already-parsed data. `entry_files` maps source path -> content
## (a list of entries, or {"entries": [...]}).
static func from_data(registry_data: Dictionary, entry_files: Dictionary, targets_data: Variant = null, scenarios_data: Variant = null) -> DialogueDatabase:
	var db := DialogueDatabase.new()
	db._load_registry(registry_data)
	var paths := entry_files.keys()
	paths.sort()
	for path in paths:
		var content: Variant = entry_files[path]
		if content is Dictionary:
			content = content.get("entries", [])
		if not content is Array:
			db.errors.append("%s: expected a list of entries" % path)
			continue
		for raw in content:
			db._add_entry(raw, path)
	db.entries.sort_custom(func(a, b): return a.id < b.id)
	db._check_references()
	db._load_targets(targets_data)
	db._load_scenarios(scenarios_data)
	return db


func _load_registry(r: Dictionary) -> void:
	registry = r
	if r.is_empty():
		errors.append("registry.json: missing or empty")
	var raw_dims: Dictionary = r.get("dimensions", {})
	for name in raw_dims:
		var def: Dictionary = raw_dims[name].duplicate(true)
		var where := "registry.json: dimension \"%s\"" % name
		match String(def.get("type", "")):
			"enum":
				var values: Array = def.get("values", [])
				if values.is_empty() or values.any(func(v): return not v is String):
					errors.append("%s: needs a list of text values" % where)
			"bool":
				def["values"] = [true, false]
			"number":
				_check_number_dim(def, where)
			_:
				errors.append("%s: type must be enum, bool or number" % where)
		for c in def.get("contexts", []):
			if not r.get("contexts", {}).has(c):
				errors.append("%s: unknown context \"%s\"" % [where, c])
		if def.has("from"):
			_check_source(def, where)
		dims[name] = def
	contexts = r.get("contexts", {})
	if contexts.is_empty():
		errors.append("registry.json: no contexts defined")
	for c in contexts:
		for axis in contexts[c].get("axes", []):
			if not dims.has(axis):
				errors.append("registry.json: context \"%s\" axis \"%s\" is not a dimension" % [c, axis])
	var speakers: Dictionary = r.get("speakers", {})
	var villagers: Dictionary = speakers.get("villagers", {})
	var names := villagers.keys()
	names.sort()
	for v in names:
		var p := String(villagers[v].get("personality", ""))
		var s := String(villagers[v].get("species", ""))
		if not p in speakers.get("personalities", []):
			errors.append("registry.json: villager \"%s\" has unknown personality \"%s\"" % [v, p])
		if not s in speakers.get("species", []):
			errors.append("registry.json: villager \"%s\" has unknown species \"%s\"" % [v, s])
		profiles.append({"id": v, "personality": p, "species": s, "villager": v})
	if profiles.is_empty():
		# No individuals yet: cover every personality/species combination.
		var species: Array = speakers.get("species", [])
		for p in speakers.get("personalities", []):
			for s in (species if not species.is_empty() else [""]):
				profiles.append({"id": p + ("/" + s if s != "" else ""), "personality": p, "species": s, "villager": ""})
	for rule in r.get("exclusions", []):
		exclusions.append({"when": DialogueConditions.normalize(rule.get("when"), dims, errors, "registry.json exclusion"), "reason": String(rule.get("reason", ""))})
		if String(rule.get("reason", "")) == "":
			errors.append("registry.json: every exclusion needs a reason")
	for rule in r.get("unknown", []):
		unknowns.append({"when": DialogueConditions.normalize(rule.get("when"), dims, errors, "registry.json unknown"), "reason": String(rule.get("note", "not modelled yet"))})


## A dimension read from the save: exactly one of
##   {"record": "cult"}                         a field of the villager's record
##   {"relationship": "affinity", "default": 0} how the villager regards the player
##   {"memory": {...}}                          bool: do they remember such an event?
##   {"memory": {...}, "note": "feeling", "default": "none"}
##                                              enum/number: their note on the latest one
## memory filters (all optional): kind, role (the villager's), with (another
## participant), details (must contain these), not_followed_by (no event of
## this kind links back to it, e.g. a dispute nobody settled).
func _check_source(def: Dictionary, where: String) -> void:
	var src: Variant = def.from
	if not src is Dictionary:
		errors.append("%s: from must be an object" % where)
		return
	for k in src:
		if not k in SOURCE_KEYS:
			errors.append("%s: from has unknown field \"%s\"" % [where, k])
	var kinds := ["record", "relationship", "memory"].filter(func(k): return src.has(k))
	if kinds.size() != 1:
		errors.append("%s: from needs exactly one of record, relationship or memory" % where)
		return
	match kinds[0]:
		"record":
			if not src.record in RECORD_FIELDS:
				errors.append("%s: record field must be one of %s" % [where, RECORD_FIELDS])
		"relationship":
			if not src.relationship is String or def.type != "number":
				errors.append("%s: relationship sources need a value name and a number dimension" % where)
		"memory":
			if not src.memory is Dictionary:
				errors.append("%s: memory must be an object" % where)
				return
			for k in src.memory:
				if not k in MEMORY_KEYS:
					errors.append("%s: memory has unknown filter \"%s\" (use %s)" % [where, k, MEMORY_KEYS])
			if src.memory.has("details") and not src.memory.details is Dictionary:
				errors.append("%s: memory details must be an object" % where)
			if src.has("note") == (def.type == "bool"):
				errors.append("%s: a bool reads whether a memory exists; other types read a note, so give one" % where)
	if src.has("default") and not _valid_value(def, src.default):
		errors.append("%s: default %s isn't a valid value" % [where, src.default])


func _valid_value(def: Dictionary, v: Variant) -> bool:
	match def.type:
		"bool": return v is bool
		"enum": return v in def.get("values", [])
		"number": return (v is int or v is float) and v >= float(def.get("min", 0)) and v <= float(def.get("max", 0))
	return false


## Actions a choice can lead to: a list of names, or {name: {"remember": kind}}
## where picking it is remembered as an event of that kind.
func action_memory(action: String) -> String:
	var actions: Variant = registry.get("actions", [])
	if actions is Dictionary and actions.get(action) is Dictionary:
		return String(actions[action].get("remember", ""))
	return ""


func _check_number_dim(def: Dictionary, where: String) -> void:
	def["step"] = 1.0 if def.get("integer", true) else 0.001
	var lo := float(def.get("min", 0))
	var hi := float(def.get("max", 0))
	var buckets: Dictionary = def.get("buckets", {})
	if buckets.is_empty():
		errors.append("%s: numbers need named buckets" % where)
		return
	var ranges := []
	for b in buckets:
		var range_: Array = buckets[b]
		if range_.size() != 2 or range_[0] > range_[1] or range_[0] < lo or range_[1] > hi:
			errors.append("%s: bucket \"%s\" must be [low, high] within %s..%s" % [where, b, lo, hi])
			continue
		ranges.append([float(range_[0]), float(range_[1]), b])
	ranges.sort_custom(func(a, b): return a[0] < b[0])
	for i in range(1, ranges.size()):
		if ranges[i][0] <= ranges[i - 1][1]:
			errors.append("%s: buckets \"%s\" and \"%s\" overlap" % [where, ranges[i - 1][2], ranges[i][2]])
	def["bucket_order"] = ranges.map(func(x): return x[2])


func _add_entry(raw: Variant, path: String) -> void:
	if not raw is Dictionary:
		errors.append("%s: entry is not an object" % path)
		return
	var id := String(raw.get("id", ""))
	var where := "%s: %s" % [path, id if id != "" else "(entry without id)"]
	if id == "":
		errors.append("%s: every entry needs an id" % path)
		return
	if by_id.has(id):
		errors.append("%s: duplicate id (also in %s)" % [where, by_id[id].source])
		return
	for key in raw:
		if not key in ENTRY_KEYS:
			errors.append("%s: unknown field \"%s\"" % [where, key])
	var e := {"id": id, "source": path}
	e.speaker = _parse_speaker(raw.get("speaker", "shared"), where)
	e.context = String(raw.get("context", ""))
	if e.context != "" and not contexts.has(e.context):
		errors.append("%s: unknown context \"%s\"" % [where, e.context])
	e.when = DialogueConditions.normalize(raw.get("when"), dims, errors, where)
	e.priority = float(raw.get("priority", 0))
	e.weight = float(raw.get("weight", 1))
	if e.weight <= 0:
		errors.append("%s: weight must be above 0" % where)
	e.repeat = raw.get("repeat", {})
	for k in e.repeat:
		if not k in ["cooldown", "max_uses"] or not (e.repeat[k] is float or e.repeat[k] is int) or e.repeat[k] < 0:
			errors.append("%s: repeat takes cooldown and max_uses (numbers)" % where)
		elif k == "cooldown" and e.repeat[k] > VillagerState.RECENT_LINES:
			errors.append("%s: cooldown can be at most %d (lines a save remembers)" % [where, VillagerState.RECENT_LINES])
	if raw.has("text") == raw.has("lines"):
		errors.append("%s: needs exactly one of text or lines" % where)
	var lines: Array = [raw.get("text")] if raw.has("text") else raw.get("lines", [])
	if lines.is_empty() or lines.any(func(l): return not l is String or l.strip_edges() == ""):
		errors.append("%s: text must be non-empty" % where)
		lines = lines.filter(func(l): return l is String)
	e.lines = lines
	e.text_key = text_key(lines)
	e.words = 0
	for l in lines:
		e.words += l.split(" ", false).size()
	e.templated = lines.any(func(l): return "{" in l)
	e.choices = []
	var choice_ids := {}
	for c in raw.get("choices", []):
		var cid := String(c.get("id", "")) if c is Dictionary else ""
		var cwhere := "%s choice \"%s\"" % [where, cid]
		if cid == "" or choice_ids.has(cid):
			errors.append("%s: choices need unique ids" % where)
			continue
		choice_ids[cid] = true
		for key in c:
			if not key in CHOICE_KEYS:
				errors.append("%s: unknown field \"%s\"" % [cwhere, key])
		if String(c.get("text", "")).strip_edges() == "":
			errors.append("%s: needs text" % cwhere)
		if not c.has("next"):
			errors.append("%s: needs next (an entry id, or \"end\")" % cwhere)
		var outcome := String(c.get("outcome", ""))
		if outcome != "" and not outcome in registry.get("actions", []):
			errors.append("%s: unknown outcome \"%s\" (add it to registry actions)" % [cwhere, outcome])
		e.choices.append({"id": cid, "text": String(c.get("text", "")), "outcome": outcome, "next": String(c.get("next", "end")),
			"when": DialogueConditions.normalize(c.get("when"), dims, errors, cwhere)})
	var entry_dims := DialogueConditions.referenced_dims(e.when)
	e.state_dims = entry_dims.keys()
	e.state_dims.sort()
	for c in e.choices:
		DialogueConditions.referenced_dims(c.when, entry_dims)
	for d in entry_dims:
		if e.context != "" and not dim_applies(d, e.context):
			errors.append("%s: dimension \"%s\" doesn't exist in context \"%s\"" % [where, d, e.context])
	entries.append(e)
	by_id[id] = e


## Whether dimension `dim` is defined for `context`.
func dim_applies(dim: String, context: String) -> bool:
	var allowed: Array = dims.get(dim, {}).get("contexts", [])
	return allowed.is_empty() or context in allowed


func _parse_speaker(raw: Variant, where: String) -> Dictionary:
	var s := String(raw)
	if s == "shared":
		return {"scope": "shared", "id": ""}
	var parts := s.split(":")
	var speakers: Dictionary = registry.get("speakers", {})
	if parts.size() != 2 or not parts[0] in SCOPES:
		errors.append("%s: speaker must be shared, personality:<id>, species:<id> or villager:<id>" % where)
		return {"scope": "shared", "id": ""}
	var known: Variant = speakers.get({"personality": "personalities", "species": "species", "villager": "villagers"}[parts[0]], [])
	if not parts[1] in known:
		errors.append("%s: unknown %s \"%s\"" % [where, parts[0], parts[1]])
	return {"scope": parts[0], "id": parts[1]}


func _check_references() -> void:
	for e in entries:
		for c in e.choices:
			if c.next != "end" and not by_id.has(c.next):
				errors.append("%s: %s choice \"%s\" leads to missing entry \"%s\"" % [e.source, e.id, c.id, c.next])


func _load_targets(data: Variant) -> void:
	if data == null:
		return
	for t in (data.get("targets", []) if data is Dictionary else []):
		var where := "targets.json: %s" % t
		if not contexts.has(String(t.get("context", ""))) and t.get("context", "any") != "any":
			errors.append("%s: unknown context" % where)
		var speaker := String(t.get("speaker", "any"))
		var parsed := {"scope": "any", "id": ""} if speaker == "any" else _parse_speaker(speaker, where)
		targets.append({"context": String(t.get("context", "any")), "speaker": parsed,
			"min_selectable": int(t.get("min_selectable", 0)), "min_specific": int(t.get("min_specific", 0)), "gate": bool(t.get("gate", false))})


func _load_scenarios(data: Variant) -> void:
	if data == null:
		return
	for s in (data.get("scenarios", []) if data is Dictionary else []):
		var where := "scenarios.json: %s" % s.get("id", "?")
		if not profiles.any(func(p): return p.id == s.get("speaker")):
			errors.append("%s: unknown speaker profile \"%s\"" % [where, s.get("speaker")])
		if not contexts.has(String(s.get("context", ""))):
			errors.append("%s: unknown context" % where)
		scenarios.append(s)


func profile(id: String) -> Dictionary:
	for p in profiles:
		if p.id == id:
			return p
	return {}


## Entries a context starts with (follow-up nodes have no context).
func entries_for_context(context: String) -> Array:
	return entries.filter(func(e): return e.context == context)


static func text_key(lines: Array) -> String:
	return "\n".join(lines.map(func(l): return " ".join(String(l).to_lower().split(" ", false))))


static func _read_json(path: String, errs: Array, optional := false) -> Variant:
	if not FileAccess.file_exists(path):
		if not optional:
			errs.append("%s: file not found" % path)
		return null
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		errs.append("%s:%d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return null
	return json.data


static func _json_files(dir: String) -> Array:
	var out := []
	var d := DirAccess.open(dir)
	if d == null:
		return out
	for f in d.get_files():
		if f.ends_with(".json"):
			out.append(dir.path_join(f))
	for sub in d.get_directories():
		out.append_array(_json_files(dir.path_join(sub)))
	out.sort()
	return out
