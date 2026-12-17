class_name SaveFile
extends RefCounted
## A save file on disk: versioned JSON holding only what happened in that
## game. Authored content (villager definitions, dialogue) is never copied in,
## so content updates don't break saves. World, clock and session metadata travel with villagers.
##
## Changing the format: bump VERSION and add a step to _migrate that turns a
## VERSION-1 file into a VERSION one. Old saves are upgraded on load, one step
## at a time; files from a newer game are refused rather than damaged.

const FORMAT := "it_game_save"
const VERSION := 3
const DIR := "user://saves"


static func slot_path(slot: String) -> String:
	return DIR.path_join(slot + ".json")


static func encode(villagers: VillagerState, sections := {}) -> Dictionary:
	return sections.merged({"format": FORMAT, "version": VERSION, "villagers": villagers.to_dict()}, true)


## Rebuilds the game state from file data, or null with `errors` listed.
static func decode(cat: VillagerCatalog, data: Variant, errors: Array, warnings := [], sections := {}) -> VillagerState:
	if not data is Dictionary or data.get("format") != FORMAT:
		errors.append("not a save file")
		return null
	var raw_version: Variant = data.get("version", 0)
	if not (raw_version is float or raw_version is int) or raw_version != int(raw_version):
		errors.append("invalid save version")
		return null
	var version := int(raw_version)
	if version > VERSION:
		errors.append("save is version %d; this game reads up to %d" % [version, VERSION])
		return null
	if version < 1:
		errors.append("save has no version")
		return null
	if data.has("villagers") and not data.villagers is Dictionary:
		errors.append("invalid villager section")
		return null
	data = _migrate(data.duplicate(true), version)
	for key in ["world", "clock_offset", "saved_at", "logout_at", "session_open"]:
		if data.has(key):
			sections[key] = data[key]
	return VillagerState.from_dict(cat, data.get("villagers", {}), errors, warnings)


## Writes atomically (a temporary file, then renamed over the old save), so a
## crash mid-save never leaves a broken file.
static func write(path: String, villagers: VillagerState, sections := {}) -> Error:
	var problems := villagers.validate()
	if not problems.is_empty():
		push_error("SaveFile: not saving invalid state: %s" % problems)
		return ERR_INVALID_DATA
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(encode(villagers, sections), "\t", true))
	f.flush()
	var status := f.get_error()
	f.close()
	if status != OK:
		return status
	return DirAccess.rename_absolute(tmp, path)


static func read(path: String, cat: VillagerCatalog, errors: Array, warnings := [], sections := {}) -> VillagerState:
	if not FileAccess.file_exists(path):
		errors.append("%s: no such save" % path)
		return null
	return decode(cat, JSON.parse_string(FileAccess.get_file_as_string(path)), errors, warnings, sections)


## Upgrades older files one version at a time.
static func _migrate(data: Dictionary, from_version: int) -> Dictionary:
	for v in range(from_version, VERSION):
		match v:
			1: data = _v1_to_v2(data)
			2: # Legacy saves start with the current map and local clock.
				data["clock_offset"] = 0
				data["logout_at"] = 0
	data.version = VERSION
	return data


## v2: event participants gained roles and events gained links; memories
## gained personal notes.
static func _v1_to_v2(data: Dictionary) -> Dictionary:
	var vs: Variant = data.get("villagers")
	if not vs is Dictionary:
		return data
	var events: Variant = vs.get("events", {})
	for id in (events if events is Dictionary else {}):
		var e: Variant = events[id]
		if e is Dictionary and e.get("participants") is Array:
			var roles := {}
			for p in e.participants:
				roles[p] = ""
			e.participants = roles
			e["links"] = {}
	var mems: Variant = vs.get("memories", {})
	for who in (mems if mems is Dictionary else {}):
		for m in (mems[who] if mems[who] is Array else []):
			if m is Dictionary and not m.has("notes"):
				m["notes"] = {}
	return data
