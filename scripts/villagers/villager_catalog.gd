class_name VillagerCatalog
extends RefCounted
## Authored villagers: who exists in the game at all, read-only. The one source
## for villager ids, species and personalities (dialogue reads its speakers
## from here). What happens to a villager in a save lives in VillagerState.
## Format and how to add a villager: data/villagers/README.md.

const PATH := "res://data/villagers/villagers.json"
const VILLAGER_KEYS := ["id", "name", "species", "personality", "colors", "visual", "notes"]
## Ids are permanent: lower case, digits and underscores, starting with a letter.
const ID_PATTERN := "^[a-z][a-z0-9_]*$"

## species id -> {name}
var species: Dictionary = {}
var personalities: Array = []
## villager id -> definition {id, name, species, personality, colors, visual}
var villagers: Dictionary = {}
## Bad data; the game and the inspection tool report these.
var errors: Array = []

static var _id_re: RegEx


static func load_file(path := PATH) -> VillagerCatalog:
	var text := FileAccess.get_file_as_string(path)
	var data: Variant = JSON.parse_string(text) if text != "" else null
	var cat := from_data(data if data is Dictionary else {})
	if not data is Dictionary:
		cat.errors.push_front("%s: missing or not a JSON object" % path)
	return cat


static func from_data(data: Dictionary) -> VillagerCatalog:
	var cat := VillagerCatalog.new()
	cat._load(data)
	return cat


static func valid_id(id: Variant) -> bool:
	if _id_re == null:
		_id_re = RegEx.create_from_string(ID_PATTERN)
	return id is String and _id_re.search(id) != null


func has(id: String) -> bool:
	return villagers.has(id)


## The authored definition (a copy), or {} for an unknown id.
func get_def(id: String) -> Dictionary:
	return villagers.get(id, {}).duplicate(true)


func ids() -> Array:
	var out := villagers.keys()
	out.sort()
	return out


## Speakers in the shape the dialogue registry uses.
func dialogue_speakers() -> Dictionary:
	var vs := {}
	for id in ids():
		vs[id] = {"personality": villagers[id].personality, "species": villagers[id].species}
	var sp := species.keys()
	sp.sort()
	return {"personalities": personalities.duplicate(), "species": sp, "villagers": vs}


func _load(data: Dictionary) -> void:
	var raw_species: Variant = data.get("species", {})
	if not raw_species is Dictionary or raw_species.is_empty():
		errors.append("species: needs at least one species")
		raw_species = {}
	for s in raw_species:
		if not valid_id(s):
			errors.append("species \"%s\": not a valid id" % s)
		species[s] = {"name": String(raw_species[s].get("name", s)) if raw_species[s] is Dictionary else s}
	var raw_pers: Variant = data.get("personalities", [])
	for p in (raw_pers if raw_pers is Array else []):
		if not valid_id(p) or p in personalities:
			errors.append("personality \"%s\": not a valid, unique id" % p)
		else:
			personalities.append(p)
	var raw_vill: Variant = data.get("villagers", [])
	if not raw_vill is Array:
		errors.append("villagers: expected a list")
		return
	for raw in raw_vill:
		_add(raw)


func _add(raw: Variant) -> void:
	if not raw is Dictionary:
		errors.append("villagers: entry is not an object")
		return
	var id: Variant = raw.get("id")
	if not valid_id(id):
		errors.append("villager %s: id must match %s" % [JSON.stringify(id), ID_PATTERN])
		return
	var where := "villager \"%s\"" % id
	if villagers.has(id):
		errors.append("%s: duplicate id" % where)
		return
	for key in raw:
		if not key in VILLAGER_KEYS:
			errors.append("%s: unknown field \"%s\"" % [where, key])
	var def := {
		"id": id,
		"name": String(raw.get("name", "")),
		"species": String(raw.get("species", "")),
		"personality": String(raw.get("personality", "")),
		"colors": {},
		"visual": String(raw.get("visual", "")),
	}
	if def.name.strip_edges() == "":
		errors.append("%s: needs a name" % where)
	if not species.has(def.species):
		errors.append("%s: unknown species \"%s\"" % [where, def.species])
	if not def.personality in personalities:
		errors.append("%s: unknown personality \"%s\"" % [where, def.personality])
	var colors: Variant = raw.get("colors", {})
	for k in (colors if colors is Dictionary else {}):
		if colors[k] is String and Color.html_is_valid(colors[k]):
			def.colors[k] = colors[k]
		else:
			errors.append("%s: colour \"%s\" must be a hex code like \"#8b6a4e\"" % [where, k])
	if def.visual != "" and not ResourceLoader.exists(def.visual):
		errors.append("%s: visual \"%s\" not found" % [where, def.visual])
	villagers[id] = def
