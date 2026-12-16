extends SceneTree
## Villager identity, persistence and integrity (SOC-01, SOC-03, TECH-02).
## Run: godot --headless --path . -s res://tests/test_villagers.gd
## Exits non-zero on failure. Expected error lines are printed by the
## invalid-data checks; only "FAIL" lines are failures.

const DIR := "user://test_saves"
const P := VillagerState.PLAYER

var failures := 0
var cat: VillagerCatalog


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	cat = VillagerCatalog.load_file()
	_catalog()
	_same_species()
	_no_duplicates()
	_no_body_needed()
	_leave_save_return()
	_villager_relationships()
	_renames_and_new_looks()
	_housing()
	_eligibility()
	_separate_saves()
	_round_trip_and_versions()
	_key_memories()
	_migration()
	_invalid_data()
	_dialogue_shares_catalog()
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(f))
	DirAccess.remove_absolute(DIR)
	print("ALL PASSED" if failures == 0 else "FAILED: %d" % failures)
	quit(1 if failures else 0)


func fresh() -> VillagerState:
	return VillagerState.new(cat)


func path(slot: String) -> String:
	return DIR.path_join(slot + ".json")


func reload(s: VillagerState, slot: String) -> VillagerState:
	check(SaveFile.write(path(slot), s) == OK, "saved to %s" % slot)
	var errors := []
	var loaded := SaveFile.read(path(slot), cat, errors)
	check(loaded != null and errors.is_empty(), "loaded %s back (%s)" % [slot, errors])
	return loaded if loaded else fresh()


func _catalog() -> void:
	print("The authored catalog")
	check(cat.errors.is_empty(), "loads without errors %s" % [cat.errors])
	check(cat.villagers.size() == 5, "five placeholder villagers")
	var by_species := {}
	for id in cat.ids():
		by_species[cat.get_def(id).species] = by_species.get(cat.get_def(id).species, 0) + 1
	check(by_species.keys().size() == 3 and by_species.values().max() >= 2,
		"elk, beaver and raccoon, some species shared (%s)" % by_species)


func _same_species() -> void:
	print("Two villagers of the same species stay distinct")
	var s := fresh()
	check(cat.get_def("villager_1").species == cat.get_def("villager_4").species, "villager_1 and villager_4 are both elk")
	s.arrive("villager_1")
	s.arrive("villager_4")
	s.set_condition("villager_1", "zombie")
	s.set_relationship(P, VillagerState.ref("villager_1"), "affinity", 40)
	check(s.ids().size() == 2 and s.record("villager_4").condition == "normal", "changing one leaves the other alone")
	check(s.relationship(P, VillagerState.ref("villager_4")).is_empty(), "the player's feelings are per individual")
	check(s.view("villager_1").name != s.view("villager_4").name, "each has their own name")


func _no_duplicates() -> void:
	print("Retrieving a villager never makes a second one")
	var s := fresh()
	for i in 3:
		s.introduce("villager_2")
		s.arrive("villager_2", i)
	s = reload(s, "dupes")
	s.introduce("villager_2")
	s.arrive("villager_2", 9)
	check(s.ids() == ["villager_2"], "one record after repeated introductions, arrivals and a reload (%s)" % [s.ids()])
	check(s.memories(VillagerState.ref("villager_2")).size() == 4, "every arrival is in their one history")
	check(s.introduce("villager_99").is_empty() and not s.has("villager_99"), "an unauthored id is refused, not invented")


func _no_body_needed() -> void:
	print("A villager exists with no body in the world")
	var nodes_before := _count(root)
	var s := fresh()
	s.arrive("villager_3")
	s.record_event("gift", [P, VillagerState.ref("villager_3")], 2, {"item": "pinecone"})
	s.depart("villager_3")
	s.arrive("villager_3")
	check(_count(root) == nodes_before, "their whole life so far created no scene nodes")
	var v := s.view("villager_3")
	check(v.name != "" and v.species == "raccoon" and ResourceLoader.exists(v.visual), "everything to build a body comes from data (%s)" % v.visual)
	for i in 2:  # build a disposable body, throw it away, build it again
		var body: Node = load(v.visual).instantiate()
		body.set_meta("villager_id", v.id)
		root.add_child(body)
		body.free()
	check(s.ids() == ["villager_3"] and s.memories(VillagerState.ref("villager_3")).size() == 4, "bodies come and go; the villager is untouched")


func _count(n: Node) -> int:
	var c := 1
	for k in n.get_children():
		c += _count(k)
	return c


func _leave_save_return() -> void:
	print("Leave, save, reload, return: history intact")
	var s := fresh()
	var elk := VillagerState.ref("villager_1")
	s.arrive("villager_1", 1)
	s.set_relationship(P, elk, "affinity", 55)
	s.set_relationship(elk, P, "affinity", -10)
	s.set_relationship(elk, P, "grudge", "the bridge")
	var talk := s.record_event("argument", [P, elk], 3, {"about": "the bridge"})
	s.depart("villager_1", 4)
	s = reload(s, "away")
	check(s.record("villager_1").residency == "away", "still exists while away")
	s.arrive("villager_1", 30)
	check(s.relationship(P, elk) == {"affinity": 55.0}, "the player's side survives (%s)" % s.relationship(P, elk))
	check(s.relationship(elk, P) == {"affinity": -10.0, "grudge": "the bridge"}, "and theirs, grudge and all (%s)" % s.relationship(elk, P))
	check(s.memories(elk).any(func(m): return m.event == talk) and s.memories(P).any(func(m): return m.event == talk),
		"both still remember why they left")
	check(s.event(talk).details == {"about": "the bridge"}, "with the details")


func _villager_relationships() -> void:
	print("Relationships between villagers survive either leaving")
	var s := fresh()
	var a := VillagerState.ref("villager_2")
	var b := VillagerState.ref("villager_5")
	s.arrive("villager_2")
	s.arrive("villager_5")
	s.set_relationship(a, b, "affinity", 70)
	s.set_relationship(b, a, "affinity", -20)  # directional: they disagree
	var shared := s.record_event("dam_built", [a, b], 5)
	s.depart("villager_2")
	s = reload(s, "rel1")
	check(s.relationship(a, b) == {"affinity": 70.0} and s.relationship(b, a) == {"affinity": -20.0}, "with one away, both directions kept")
	s.arrive("villager_2")
	s.depart("villager_5")
	s.depart("villager_2")
	s = reload(s, "rel2")
	check(s.relationship(a, b) == {"affinity": 70.0} and s.relationship(b, a) == {"affinity": -20.0}, "with both away, still kept")
	check(s.memories(b).any(func(m): return m.event == shared), "and the shared memory")


func _renames_and_new_looks() -> void:
	print("New names and models keep the same individual")
	var s := fresh()
	var r := VillagerState.ref("villager_4")
	s.arrive("villager_4")
	s.set_relationship(P, r, "affinity", 12)
	s.set_override("villager_4", "name", "Renamed Elk")
	s.set_override("villager_4", "visual", "res://assets/models/test_rig/test_rig.glb")
	s = reload(s, "looks")
	var v := s.view("villager_4")
	check(v.id == "villager_4" and v.name == "Renamed Elk" and v.visual.ends_with("test_rig.glb"), "this save's new name and model apply (%s)" % v.name)
	check(s.relationship(P, r) == {"affinity": 12.0}, "relationships follow the id, not the name or model")
	s.set_override("villager_4", "name", null)
	check(s.view("villager_4").name == cat.get_def("villager_4").name, "clearing it gives back the authored name")
	# A content update renames the villager: the save still loads, same person.
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(VillagerCatalog.PATH))
	for d in data.villagers:
		if d.id == "villager_4":
			d.name = "Owner's Final Name"
	var updated := VillagerCatalog.from_data(data)
	var errors := []
	var s2 := SaveFile.read(path("looks"), updated, errors)
	check(s2 != null and s2.view("villager_4").name == "Renamed Elk", "a content update loads the old save (save's rename still wins)")
	s2.set_override("villager_4", "name", null)
	check(s2.view("villager_4").name == "Owner's Final Name" and s2.relationship(P, r) == {"affinity": 12.0}, "the new authored name, same history")


func _housing() -> void:
	print("Homes change without touching the villager")
	var s := fresh()
	var r := VillagerState.ref("villager_3")
	s.arrive("villager_3", 1)
	s.set_relationship(P, r, "affinity", 33)
	var cabin := s.add_property("starter_cabin")
	var lodge := s.add_property("lodge")
	s.assign_home("villager_3", cabin)
	var history := s.memories(r)
	s.set_building(cabin, "big_cabin")  # upgrade in place
	s.set_interior(cabin, {"style": "cozy"})
	check(s.record("villager_3").home == cabin and s.property(cabin).building == "big_cabin", "upgraded around them")
	s.assign_home("villager_3", lodge)  # moved
	check(s.occupants(cabin).is_empty() and s.occupants(lodge) == ["villager_3"], "reassigned to another home")
	s.set_building(lodge, "manor")  # replaced
	s = reload(s, "housing")
	check(s.ids() == ["villager_3"] and s.memories(r) == history and s.relationship(P, r) == {"affinity": 33.0},
		"same record, memories and relationships throughout")
	check(s.property(cabin).interior == {"style": "cozy"} and s.property(lodge).building == "manor", "homes keep their own setup")
	s.assign_home("villager_3", "")
	check(s.record("villager_3").home == "" and s.record("villager_3").residency == "resident", "a resident can have no home")


func _eligibility() -> void:
	print("An early resident can have everything a late arrival can")
	var s := fresh()
	s.arrive("villager_1", 1)
	var starter := s.add_property("starter_cabin")
	s.assign_home("villager_1", starter)
	s.arrive("villager_5", 200)
	var best := s.add_property("grand_lodge")
	check(s.can_house("villager_1", best) == s.can_house("villager_5", best) and s.can_house("villager_1", best),
		"both may live in the best home")
	s.assign_home("villager_1", best)
	check(s.record("villager_1").home == best, "the day-one resident moves in without leaving and coming back")
	s.set_building(starter, "grand_lodge")
	check(s.can_house("villager_5", starter), "and their old starter can become anything")


func _separate_saves() -> void:
	print("Separate saves don't share villagers")
	var a := fresh()
	a.arrive("villager_1")
	a.set_relationship(P, VillagerState.ref("villager_1"), "affinity", 80)
	SaveFile.write(path("slot_a"), a)
	var b := fresh()
	b.arrive("villager_1")
	b.set_relationship(P, VillagerState.ref("villager_1"), "affinity", -80)
	b.set_cult("villager_1", "devoted")
	SaveFile.write(path("slot_b"), b)
	check(a.relationship(P, VillagerState.ref("villager_1")) == {"affinity": 80}, "in memory, one doesn't touch the other")
	var errors := []
	var la := SaveFile.read(path("slot_a"), cat, errors)
	var lb := SaveFile.read(path("slot_b"), cat, errors)
	check(la.relationship(P, VillagerState.ref("villager_1")) == {"affinity": 80.0} and la.record("villager_1").cult == "nonmember", "slot A is as left")
	check(lb.relationship(P, VillagerState.ref("villager_1")) == {"affinity": -80.0} and lb.record("villager_1").cult == "devoted", "slot B is as left")
	# The game's own slots: loading one replaces the current game wholesale.
	var gs: Node = root.get_node("GameState")
	gs.new_game()
	gs.villagers.arrive("villager_2")
	var before: VillagerState = gs.villagers
	check(before.has("villager_2"), "the game's own state works from the start")
	check(not gs.load_slot("no_such_slot_xyz").is_empty() and gs.villagers == before, "a failed load leaves the current game alone")


func _round_trip_and_versions() -> void:
	print("Round trip and save versions")
	var s := fresh()
	for id in cat.ids():
		s.arrive(id, 1)
	var home := s.add_property("starter_cabin")
	s.assign_home("villager_1", home)
	s.set_relationship(VillagerState.ref("villager_1"), VillagerState.ref("villager_2"), "affinity", 5)
	s.record_event("festival", [P] + cat.ids().map(func(id): return VillagerState.ref(id)), 7)
	var once := reload(s, "round")
	var twice := reload(once, "round2")
	check(JSON.stringify(once.to_dict()) == JSON.stringify(twice.to_dict()), "save -> load -> save -> load is lossless")
	check(once.ids() == s.ids() and once.property_ids() == s.property_ids() and once.view("villager_1").home == home
		and once.memories(P).size() == 1 and once.relationship(VillagerState.ref("villager_1"), VillagerState.ref("villager_2")) == {"affinity": 5.0},
		"everything came back")
	var data := SaveFile.encode(s)
	var errors := []
	check(data.version == SaveFile.VERSION and data.format == SaveFile.FORMAT, "files carry their format and version")
	data.version = SaveFile.VERSION + 1
	check(SaveFile.decode(cat, data, errors) == null and errors.size() == 1, "a save from a newer game is refused (%s)" % errors)
	errors.clear()
	data.erase("version")
	check(SaveFile.decode(cat, data, errors) == null, "an unversioned file is refused")
	errors.clear()
	var no_villagers := {"format": SaveFile.FORMAT, "version": SaveFile.VERSION}
	check(SaveFile.decode(cat, no_villagers, errors) != null, "missing sections load as empty (older or smaller saves)")
	var orphan := SaveFile.encode(s)
	orphan.villagers.records["villager_retired"] = {"residency": "away", "home": "", "cult": "nonmember", "condition": "normal", "overrides": {}}
	var warnings := []
	errors.clear()
	var lo := SaveFile.decode(cat, orphan, errors, warnings)
	check(lo != null and lo.has("villager_retired") and warnings.size() == 1, "a villager removed from content is kept, with a warning")


func _key_memories() -> void:
	print("Key memories: letters, gifts, disputes and settlements")
	var s := fresh()
	var elk := VillagerState.ref("villager_1")
	var elk2 := VillagerState.ref("villager_4")
	var beaver := VillagerState.ref("villager_2")
	for id in ["villager_1", "villager_4", "villager_2"]:
		s.arrive(id)
	var letter := s.record_event("letter", {P: "sender", elk: "recipient"}, 3,
		{"text": "fuck you", "read": true}, {"stationery": "item:birch_paper"})
	s.set_memory_note(elk, letter, "feeling", "insulted")
	s.set_memory_note(elk, letter, "kept", true)
	var gift := s.record_event("gift", {P: "giver", beaver: "receiver"}, 4, {}, {"item": "item:pinecone"})
	s.set_memory_note(beaver, gift, "reaction", "loved")
	var dispute := s.record_event("dispute", {elk: "disputant", elk2: "disputant"}, 5, {"about": "devotion"})
	var settled := s.record_event("dispute_settled", {P: "mediator", elk: "satisfied", elk2: "settled_against"}, 9,
		{"how": "separation"}, {"settles": "event:" + dispute})
	s.remember(beaver, settled)  # heard about it
	s.set_memory_note(beaver, settled, "heard_from", elk)
	for id in ["villager_1", "villager_4", "villager_2"]:
		s.depart(id)
	s = reload(s, "memories")
	for id in ["villager_1", "villager_4", "villager_2"]:
		s.arrive(id)
	var l := s.event(letter)
	check(l.participants == {P: "sender", elk: "recipient"} and l.details.text == "fuck you" and l.links.stationery == "item:birch_paper",
		"the letter keeps who sent it to whom, what it said and what it was written on")
	check(s.memory(elk, letter).notes == {"feeling": "insulted", "kept": true}, "and the elk's own take on it (%s)" % s.memory(elk, letter).notes)
	check(s.memory(P, letter).notes.is_empty(), "the sender's memory of it is separate")
	check(s.find_events({"kind": "gift", "involving": beaver, "role": "receiver"}) == [gift], "find the gifts a villager has received")
	check(s.find_events({"kind": "gift", "involving": elk, "role": "receiver"}).is_empty(), "and not someone else's")
	check(s.find_events({"linked_to": "event:" + dispute}) == [settled], "find what settled a dispute")
	check(s.find_events({"kind": "dispute", "involving": elk2}) == [dispute] and s.event(dispute).details == {"about": "devotion"},
		"the dispute itself is unchanged history")
	check(s.memories(beaver, "dispute_settled").size() == 1 and s.memory(beaver, settled).notes.heard_from == elk,
		"a bystander remembers hearing about it, and from whom")
	check(s.memories(elk).map(func(m): return s.event(m.event).kind) == ["arrived", "letter", "dispute", "dispute_settled", "departed", "arrived"],
		"a villager's memories in order, across leaving and returning")
	var node := Node.new()
	check(s.record_event("letter", {P: "sender"}, 1, {"paper": node}) == "", "details that can't be saved are refused")
	node.free()
	check(s.record_event("Letter Sent", {P: "sender"}) == "", "a badly formed kind is refused")
	check(s.validate().is_empty(), "and the state stays valid")


func _migration() -> void:
	print("Version 1 saves upgrade")
	var v1 := {"format": SaveFile.FORMAT, "version": 1, "villagers": {
		"records": {"villager_1": {"residency": "resident", "home": "", "cult": "nonmember", "condition": "normal", "overrides": {}}},
		"relationships": {P: {"villager:villager_1": {"affinity": 5}}},
		"events": {"event_1": {"kind": "arrived", "day": 1, "participants": ["villager:villager_1"], "details": {}}},
		"memories": {"villager:villager_1": [{"event": "event_1"}]}, "properties": {}}}
	var errors := []
	var s := SaveFile.decode(cat, v1, errors)
	check(s != null and errors.is_empty(), "a version 1 save loads (%s)" % [errors])
	if s:
		check(s.event("event_1").participants == {"villager:villager_1": ""} and s.event("event_1").links == {}, "its events gain roles and links")
		check(s.memory("villager:villager_1", "event_1").notes == {}, "its memories gain notes")
		check(s.relationship(P, "villager:villager_1") == {"affinity": 5}, "nothing else changes")


func _invalid_data() -> void:
	print("Invalid and duplicate ids are caught")
	var base := {"species": {"elk": {}}, "personalities": ["a"]}
	var dup := base.duplicate(true)
	dup.villagers = [{"id": "elk_1", "name": "A", "species": "elk", "personality": "a"},
		{"id": "elk_1", "name": "B", "species": "elk", "personality": "a"}]
	var c := VillagerCatalog.from_data(dup)
	check(c.errors.any(func(e): return "duplicate id" in e) and c.villagers.size() == 1, "duplicate villager id (%s)" % [c.errors])
	var bad := base.duplicate(true)
	bad.villagers = [{"id": "Elk One", "name": "A", "species": "elk", "personality": "a"},
		{"id": "elk_2", "name": "", "species": "moose", "personality": "zz", "colors": {"body": "brownish"}, "visual": "res://nope.glb", "mood": 1}]
	c = VillagerCatalog.from_data(bad)
	for want in ["id must match", "needs a name", "unknown species", "unknown personality", "colour", "not found", "unknown field"]:
		check(c.errors.any(func(e): return want in e), "catches: %s" % want)
	var dup_pers := base.duplicate(true)
	dup_pers.personalities = ["a", "a"]
	check(not VillagerCatalog.from_data(dup_pers).errors.is_empty(), "duplicate personality")

	var s := fresh()
	s.arrive("villager_1")
	var good := SaveFile.encode(s)
	var cases := {
		"a bad record id": func(d): d.villagers.records["Not Valid"] = {},
		"a home that doesn't exist": func(d): d.villagers.records.villager_1.home = "property_9",
		"an unknown residency": func(d): d.villagers.records.villager_1.residency = "limbo",
		"a relationship with someone never introduced": func(d): d.villagers.relationships = {P: {"villager:villager_2": {"affinity": 1}}},
		"a memory of a missing event": func(d): d.villagers.memories = {P: [{"event": "event_99"}]},
		"an event linking to a missing event": func(d): d.villagers.events.event_1.links = {"settles": "event:event_99"},
		"a badly formed link": func(d): d.villagers.events.event_1.links = {"item": "pinecone"},
		"memory notes that aren't an object": func(d): d.villagers.memories["villager:villager_1"][0].notes = 5,
		"an event with an unknown participant": func(d): d.villagers.events.event_1.participants["villager:ghost"] = "",
	}
	for what in cases:
		var d: Dictionary = good.duplicate(true)
		cases[what].call(d)
		var errors := []
		check(SaveFile.decode(cat, d, errors) == null and not errors.is_empty(), "refuses a save with %s (%s)" % [what, errors[0] if errors else ""])
	s.set_relationship(P, "villager:villager_2", "affinity", 1)  # not introduced: refused (prints an error)
	check(s.relationship(P, "villager:villager_2").is_empty(), "the live state refuses a dangling reference too")
	check(s.validate().is_empty(), "and stays valid")


func _dialogue_shares_catalog() -> void:
	print("Dialogue reads its speakers from the same catalog")
	var db := DialogueDatabase.load_dir("res://data/dialogue")
	check(db.errors.is_empty(), "dialogue data loads (%s)" % [db.errors])
	check(db.profiles.map(func(p): return p.villager) == cat.ids(), "one villager list for both (%s)" % [db.profiles.map(func(p): return p.villager)])
