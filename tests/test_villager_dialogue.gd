extends SceneTree
## Dialogue driven by a save's villagers and memories (TEXT-02).
## Run: godot --headless --path . -s res://tests/test_villager_dialogue.gd
## Exits non-zero on failure. Expected error lines come from the refusal
## checks; only "FAIL" lines are failures.

const P := VillagerState.PLAYER
const DIR := "user://test_saves"

var failures := 0
var cat: VillagerCatalog
var db: DialogueDatabase
var rng := RandomNumberGenerator.new()


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	cat = VillagerCatalog.load_file()
	db = DialogueDatabase.load_dir("res://data/dialogue")
	rng.seed = 7
	check(db.errors.is_empty(), "dialogue data loads (%s)" % [db.errors])
	_state_from_save()
	_first_meeting()
	_memories_steer_lines()
	_choices_become_memories()
	_history_persists()
	_bad_sources()
	_coverage_sees_memories()
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(f))
	DirAccess.remove_absolute(DIR)
	print("ALL PASSED" if failures == 0 else "FAILED: %d" % failures)
	quit(1 if failures else 0)


func reload(s: VillagerState) -> VillagerState:
	SaveFile.write(DIR.path_join("dlg.json"), s)
	var errors := []
	var out := SaveFile.read(DIR.path_join("dlg.json"), cat, errors)
	check(out != null, "save and reload (%s)" % [errors])
	return out if out else s


func say(s: VillagerState, id: String, context := "greeting", extra := {}) -> String:
	return String(VillagerDialogue.pick(db, s, id, context, rng, extra).get("id", ""))


func _state_from_save() -> void:
	print("Dialogue state comes from the save")
	var s := VillagerState.new(cat)
	s.introduce("villager_1")
	var st := VillagerDialogue.state(db, s, "villager_1")
	check(st.cult == "nonmember" and st.relationship == 0 and st.has_met == false, "a stranger: nonmember, relationship 0 (default), not met (%s)" % st)
	check(st.letter_feeling == "none" and st.got_gift_from_player == false and st.unsettled_dispute == false, "no memories yet")
	check(not st.has("season"), "season isn't in the save: the caller supplies it")
	s.set_cult("villager_1", "devoted")
	s.set_relationship(VillagerState.ref("villager_1"), P, "affinity", 45)
	st = VillagerDialogue.state(db, s, "villager_1", {"season": "winter"})
	check(st.cult == "devoted" and st.relationship == 45 and st.season == "winter", "record, their feelings toward the player, and the caller's season")
	check(VillagerDialogue.state(db, s, "villager_1", {"cult": "nonmember"}).cult == "nonmember", "extra overrides anything (testing)")
	s.set_relationship(P, VillagerState.ref("villager_1"), "affinity", -90)
	check(VillagerDialogue.state(db, s, "villager_1").relationship == 45, "it's how they regard the player, not the reverse")


func _first_meeting() -> void:
	print("Meeting is remembered, so first-meeting lines play once")
	var s := VillagerState.new(cat)
	check(say(s, "villager_1") == "sample.greet.first_meeting", "the first greeting is the first-meeting line")
	check(VillagerDialogue.state(db, s, "villager_1").has_met, "now they've met")
	check(s.find_events({"kind": "met", "involving": P}).size() == 1, "remembered as a 'met' event with the player")
	s = reload(s)
	var later := []
	for i in 5:
		later.append(say(s, "villager_1"))
	check(not "sample.greet.first_meeting" in later, "after a reload, never again (%s)" % [later])
	check(s.find_events({"kind": "met"}).size() == 1, "and met only once")
	s.depart("villager_1")
	s = reload(s)
	s.arrive("villager_1")
	check(say(s, "villager_1") != "sample.greet.first_meeting", "nor after leaving and coming back")


func _memories_steer_lines() -> void:
	print("Memories choose what they say")
	var s := VillagerState.new(cat)
	var elk := VillagerState.ref("villager_1")
	var beaver := VillagerState.ref("villager_2")
	s.arrive("villager_1")
	s.arrive("villager_2")
	say(s, "villager_1")  # get the first meeting out of the way
	var letter := s.record_event("letter", {P: "sender", elk: "recipient"}, 2, {"text": "fuck you"})
	s.set_memory_note(elk, letter, "feeling", "insulted")
	s = reload(s)
	check(VillagerDialogue.state(db, s, "villager_1").letter_feeling == "insulted", "their note on your letter becomes letter_feeling")
	check(say(s, "villager_1") == "sample.greet.letter.insulted", "so they greet you about it")
	var nice := s.record_event("letter", {P: "sender", elk: "recipient"}, 9, {"text": "sorry"})
	s.set_memory_note(elk, nice, "feeling", "touched")
	check(VillagerDialogue.state(db, s, "villager_1").letter_feeling == "touched", "the latest letter is the one that counts")
	check(VillagerDialogue.state(db, s, "villager_2").letter_feeling == "none", "the beaver got no letter")
	s.record_event("gift", {P: "giver", beaver: "receiver"}, 3, {}, {"item": "item:pinecone"})
	check(VillagerDialogue.state(db, s, "villager_2").got_gift_from_player and not VillagerDialogue.state(db, s, "villager_1").got_gift_from_player,
		"the beaver remembers your gift; the elk doesn't")
	var fight := s.record_event("dispute", {elk: "disputant", beaver: "disputant"}, 4, {"about": "the dam"})
	check(VillagerDialogue.state(db, s, "villager_2").unsettled_dispute, "an unsettled dispute")
	check(say(s, "villager_2", "chat") == "sample.chat.dispute", "and they talk about it")
	s.record_event("dispute_settled", {P: "mediator", elk: "satisfied", beaver: "settled_against"}, 6, {}, {"settles": "event:" + fight})
	check(not VillagerDialogue.state(db, s, "villager_2").unsettled_dispute, "settled: they move on")
	check(say(s, "villager_2", "chat") != "sample.chat.dispute", "and stop bringing it up")
	check(s.event(fight).details == {"about": "the dam"}, "while the dispute stays in history")


func _choices_become_memories() -> void:
	print("Choices that matter become memories")
	var s := VillagerState.new(cat)
	s.arrive("villager_1")
	say(s, "villager_1")
	var entry := VillagerDialogue.pick(db, s, "villager_1", "patron_mentioned", rng)
	check(entry.get("id") == "sample.patron.afraid", "a nonmember fears the patron")
	s.set_cult("villager_1", "devoted")
	entry = VillagerDialogue.pick(db, s, "villager_1", "patron_mentioned", rng)
	check(entry.get("id") == "sample.patron.member", "a devoted one talks about him")
	var next := VillagerDialogue.choose(db, s, "villager_1", entry, "invite")
	var ev := s.find_events({"kind": "cult_invitation", "involving": VillagerState.ref("villager_1"), "role": "addressed"})
	check(next.is_empty() and ev.size() == 1, "inviting a friend ends the talk and is remembered as a cult_invitation")
	check(s.event(ev[0]).details == {"entry": "sample.patron.member", "choice": "invite", "outcome": "invite_to_cult"}, "with what was said")
	check(s.memories(P, "cult_invitation").size() == 1, "by the player too")
	s.set_cult("villager_1", "recruited")
	VillagerDialogue.choose(db, s, "villager_1", entry, "invite")
	check(s.find_events({"kind": "cult_invitation"}).size() == 1, "a choice that isn't open now is refused")
	s.set_cult("villager_1", "nonmember")
	s.set_relationship(VillagerState.ref("villager_1"), P, "affinity", -50)
	var upset: Dictionary = db.by_id["sample.chat.upset"]
	check(VillagerDialogue.choose(db, s, "villager_1", upset, "ask").is_empty(), "a follow-up whose conditions fail ends the talk")
	s.set_relationship(VillagerState.ref("villager_1"), P, "affinity", 10)
	check(VillagerDialogue.choose(db, s, "villager_1", upset, "ask").get("id") == "sample.chat.upset.reason", "and continues when they hold")
	check(s.find_events({"kind": "cult_invitation"}).size() == 1 and s.line_history("villager_1").uses.has("sample.chat.upset.reason"),
		"ordinary replies aren't events, only line history")


func _history_persists() -> void:
	print("What they've said is saved")
	var reg: Dictionary = db.registry.duplicate(true)
	var lines := [
		{"id": "once", "context": "greeting", "priority": 5, "repeat": {"max_uses": 1}, "text": "Once ever."},
		{"id": "cool", "context": "greeting", "priority": 1, "repeat": {"cooldown": 1}, "text": "Not twice running."},
		{"id": "plain", "context": "greeting", "text": "Fallback."},
	]
	var d := DialogueDatabase.from_data(reg, {"entries/t.json": lines})
	check(d.errors.is_empty(), "test dialogue loads (%s)" % [d.errors])
	var s := VillagerState.new(cat)
	var said := []
	for i in 3:
		said.append(VillagerDialogue.pick(d, s, "villager_3", "greeting", rng).id)
	check(said == ["once", "cool", "plain"], "once-only, then the cooldown line, then the fallback (%s)" % [said])
	s.depart("villager_3")
	s = reload(s)
	s.arrive("villager_3")
	check(VillagerDialogue.pick(d, s, "villager_3", "greeting", rng).id == "cool", "after leaving and a reload, the cooldown picks up where it was")
	for i in VillagerState.RECENT_LINES + 5:
		VillagerDialogue.pick(d, s, "villager_3", "greeting", rng)
	check(s.line_history("villager_3").recent.size() == VillagerState.RECENT_LINES, "recent history stays small")
	check(not "once" in s.line_history("villager_3").recent and s.line_history("villager_3").uses.once == 1, "the once-only line has scrolled out of it...")
	s = reload(s)
	var later := []
	for i in 4:
		later.append(VillagerDialogue.pick(d, s, "villager_3", "greeting", rng).id)
	check(not "once" in later, "...and still never plays again")
	check(s.line_history("villager_4").recent.is_empty(), "each villager has their own history")


func _bad_sources() -> void:
	print("Bad sources are caught")
	var cases := {
		"two sources": {"type": "bool", "from": {"record": "cult", "memory": {}}},
		"an unknown record field": {"type": "enum", "values": ["a"], "from": {"record": "home"}},
		"relationship on a non-number": {"type": "bool", "from": {"relationship": "affinity"}},
		"an unknown memory filter": {"type": "bool", "from": {"memory": {"kinds": "gift"}}},
		"a bool reading a note": {"type": "bool", "from": {"memory": {"kind": "gift"}, "note": "x"}},
		"an enum without a note": {"type": "enum", "values": ["a"], "from": {"memory": {"kind": "gift"}}},
		"an invalid default": {"type": "enum", "values": ["a"], "from": {"memory": {"kind": "gift"}, "note": "x", "default": "b"}},
	}
	for what in cases:
		var reg: Dictionary = db.registry.duplicate(true)
		reg.dimensions["bad"] = cases[what]
		var d := DialogueDatabase.from_data(reg, {})
		check(d.errors.any(func(e): return "dimension \"bad\"" in e), "catches %s" % what)
	var long_cooldown := DialogueDatabase.from_data(db.registry, {"e.json": [{"id": "x", "context": "greeting", "repeat": {"cooldown": 99}, "text": "x"}]})
	check(long_cooldown.errors.any(func(e): return "cooldown can be at most" in e), "a cooldown longer than a save remembers")


func _coverage_sees_memories() -> void:
	print("The coverage report covers memory dimensions like any other")
	var report := DialogueCoverage.analyze(db, {})
	var greeting: Dictionary = report.contexts.get("greeting", {}) if report.has("contexts") else {}
	var dims: Array = greeting.get("dims", [])
	if dims.is_empty():
		for c in report.cells:
			if c.context == "greeting":
				dims = c.state.keys()
				break
	check("letter_feeling" in dims, "greeting cells are split by letter_feeling (%s)" % [dims])
	var insulted: Array = report.cells.filter(func(c): return c.context == "greeting" and c.state.get("letter_feeling") == "insulted" and c.status != "excluded")
	var status := func(c, id): return c.entries.filter(func(e): return e.id == id).map(func(e): return e.status)
	var met: Array = insulted.filter(func(c): return c.state.has_met == "true")
	var unmet: Array = insulted.filter(func(c): return c.state.has_met == "false")
	check(not met.is_empty() and met.all(func(c): return status.call(c, "sample.greet.letter.insulted") == ["selectable"]),
		"every insulted cell (once met) offers the letter line")
	check(not unmet.is_empty() and unmet.all(func(c): return status.call(c, "sample.greet.letter.insulted") == ["shadowed"]),
		"and the report shows the first-meeting line outranking it before that")
