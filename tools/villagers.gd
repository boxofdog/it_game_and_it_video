extends SceneTree
## Prints villager data for inspection: the authored catalog, and optionally
## a save's villagers (records, homes, relationships, memories).
##
##   godot --headless --path . -s res://tools/villagers.gd
##   ... -- --slot <name>          a save slot (user://saves/<name>.json)
##   ... -- --save <path>          any save file
##
## Exit codes: 0 ok, 1 bad villager data or an unreadable save.


func _initialize() -> void:
	var args := {}
	var raw := OS.get_cmdline_user_args()
	for i in raw.size():
		if raw[i].begins_with("--") and i + 1 < raw.size():
			args[raw[i].substr(2)] = raw[i + 1]
	quit(run(args))


static func run(args: Dictionary) -> int:
	var cat := VillagerCatalog.load_file()
	print("Villager catalog (%s): %d villagers" % [VillagerCatalog.PATH, cat.villagers.size()])
	for id in cat.ids():
		var d := cat.get_def(id)
		print("  %-12s %-12s %-8s %-14s %s  %s" % [id, d.name, d.species, d.personality, d.colors, d.visual.get_file()])
	for e in cat.errors:
		print("  ERROR " + e)
	var path: String = args.get("save", SaveFile.slot_path(args.slot) if args.has("slot") else "")
	if path == "":
		return 1 if not cat.errors.is_empty() else 0
	var errors := []
	var warnings := []
	var s := SaveFile.read(path, cat, errors, warnings)
	print("\nSave %s" % path)
	for e in errors:
		print("  ERROR " + e)
	for w in warnings:
		print("  WARNING " + w)
	if s == null:
		return 1
	print(describe(s))
	return 1 if not cat.errors.is_empty() else 0


## A readable dump of one save's villagers.
static func describe(s: VillagerState) -> String:
	var out := PackedStringArray()
	out.append("Villagers introduced: %d" % s.ids().size())
	for id in s.ids():
		var v := s.view(id)
		out.append("  %s \"%s\" (%s): %s, home %s, cult %s, condition %s%s" % [id, v.get("name", "?"), v.get("species", "?"),
			v.residency, v.home if v.home != "" else "none", v.cult, v.condition,
			", changed " + str(s.record(id).overrides) if not s.record(id).overrides.is_empty() else ""])
		var said: Array = s.line_history(id).recent
		if not said.is_empty():
			out.append("    recently said: %s" % ", ".join(said))
	out.append("Properties: %d" % s.property_ids().size())
	for p in s.property_ids():
		out.append("  %s: %s, lived in by %s" % [p, s.property(p).building, s.occupants(p)])
	out.append("Relationships and memories:")
	var who_all := [VillagerState.PLAYER] + s.ids().map(func(id): return VillagerState.ref(id))
	for who in who_all:
		for to in who_all:
			var r := s.relationship(who, to)
			if not r.is_empty():
				out.append("  %s -> %s: %s" % [who, to, r])
		for m in s.memories(who):
			var e := s.event(m.event)
			var bits := PackedStringArray(["%s on day %d" % [e.kind, e.day]])
			bits.append(", ".join(e.participants.keys().map(func(p): return p + (" (%s)" % e.participants[p] if e.participants[p] != "" else ""))))
			for k in e.links:
				bits.append("%s -> %s" % [k, e.links[k]])
			if not e.details.is_empty():
				bits.append(str(e.details))
			if not m.notes.is_empty():
				bits.append("their notes " + str(m.notes))
			out.append("  %s remembers %s: %s" % [who, m.event, "; ".join(bits)])
	return "\n".join(out)
