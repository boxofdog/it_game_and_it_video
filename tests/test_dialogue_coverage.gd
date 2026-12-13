extends SceneTree
## Dialogue coverage auditor checks (TEXT-06), using synthetic fixtures.
## Run: godot --headless --path . -s res://tests/test_dialogue_coverage.gd
## Exits non-zero on failure.

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures += 1


func registry() -> Dictionary:
	return {
		"dimensions": {
			"relationship": {"type": "number", "min": -100, "max": 100, "buckets": {"hostile": [-100, -31], "neutral": [-30, 29], "friendly": [30, 100]}},
			"cult": {"type": "enum", "values": ["nonmember", "recruited", "devoted"]},
			"mood": {"type": "enum", "values": ["calm", "upset"]},
			"has_met": {"type": "bool"},
		},
		"contexts": {"greeting": {"axes": ["cult", "relationship"]}},
		"speakers": {"personalities": ["a", "b"], "species": ["elk"], "villagers": {"v1": {"personality": "a", "species": "elk"}, "v2": {"personality": "b", "species": "elk"}}},
		"actions": ["leave"],
	}


func build(entries: Array, reg: Dictionary = registry(), targets: Variant = null, scenarios: Variant = null) -> DialogueDatabase:
	return DialogueDatabase.from_data(reg, {"entries/test.json": entries}, targets, scenarios)


func cell(report: Dictionary, speaker: String, state: Dictionary, context := "greeting") -> Dictionary:
	for c in report.cells:
		if c.speaker != speaker or c.context != context:
			continue
		var ok := true
		for k in state:
			if c.state.get(k, state[k]) != state[k]:
				ok = false
		if ok:
			return c
	return {}


func row(c: Dictionary, id: String) -> Dictionary:
	for r in c.get("entries", []):
		if r.id == id:
			return r
	return {}


func warning_codes(report: Dictionary) -> Array:
	return report.warnings.map(func(w): return "%s:%s" % [w.code, w.id])


func _initialize() -> void:
	test_conditions()
	test_generic_counted_once()
	test_zero_then_fallback()
	test_shadowing_and_invalid()
	test_numeric_boundaries()
	test_excluded_vs_unknown()
	test_duplicates_and_choices()
	test_selector_repeat_limits()
	test_extensible_and_deterministic()
	test_cli()
	print("FAILED: %d" % failures if failures else "ALL PASSED")
	quit(1 if failures else 0)


func test_conditions() -> void:
	print("Conditions: AND/OR/NOT, shorthand, missing fields")
	var dims: Dictionary = registry().dimensions
	var errs := []
	var cond := DialogueConditions.normalize({"any": [{"cult": "devoted"}, {"all": [{"relationship": ">=30"}, {"not": {"mood": "upset"}}]}]}, dims, errs, "t")
	check(errs.is_empty(), "nested shorthand normalizes cleanly")
	check(DialogueConditions.matches(cond, {"cult": "devoted", "relationship": -50, "mood": "upset"}), "OR: first branch")
	check(DialogueConditions.matches(cond, {"cult": "nonmember", "relationship": 30, "mood": "calm"}), "AND + NOT: second branch at boundary 30")
	check(not DialogueConditions.matches(cond, {"cult": "nonmember", "relationship": 29, "mood": "calm"}), "just below the threshold fails")
	check(not DialogueConditions.matches(cond, {"cult": "nonmember", "relationship": 80, "mood": "upset"}), "NOT blocks")
	var not_upset := DialogueConditions.normalize({"not": {"mood": "upset"}}, dims, errs, "t")
	check(DialogueConditions.evaluate(not_upset, {}) == DialogueConditions.MISSING and not DialogueConditions.matches(not_upset, {}), "a missing field never matches, even under NOT")
	check(DialogueConditions.explain(not_upset, {}).contains("missing"), "explanation names the missing field")
	check(DialogueConditions.matches(DialogueConditions.normalize({"relationship": "friendly"}, dims, errs, "t"), {"relationship": 30}), "bucket names work as conditions")
	check(DialogueConditions.matches(DialogueConditions.normalize({"cult": ["recruited", "devoted"]}, dims, errs, "t"), {"cult": "recruited"}), "lists mean any of")
	check(DialogueConditions.matches(DialogueConditions.normalize({"cult": "!devoted"}, dims, errs, "t"), {"cult": "recruited"}), "!value means not")
	errs.clear()
	DialogueConditions.normalize({"cult": "zealot"}, dims, errs, "t")
	DialogueConditions.normalize({"moood": "calm"}, dims, errs, "t")
	DialogueConditions.normalize({"relationship": "besties"}, dims, errs, "t")
	DialogueConditions.normalize({"cult": ">=3"}, dims, errs, "t")
	check(errs.size() == 4, "bad value, dimension, bucket and type are errors (%d)" % errs.size())


func test_generic_counted_once() -> void:
	print("A generic greeting counts once and never as bespoke")
	var db := build([
		{"id": "hello", "context": "greeting", "text": "Hello there."},
		{"id": "friendly", "context": "greeting", "priority": 1, "when": {"relationship": "friendly"}, "text": "Good to see you!"},
	])
	var r := DialogueCoverage.analyze(db)
	var generic_cells: Array = r.cells.filter(func(c): return row(c, "hello").get("status") == "selectable")
	check(generic_cells.size() > 4, "generic line is selectable in many cells (%d)" % generic_cells.size())
	check(r.corpus.unique_variants == 2 and r.corpus.unique_words == 6, "corpus counts it once (%d variants, %d words)" % [r.corpus.unique_variants, r.corpus.unique_words])
	check(generic_cells.all(func(c): return c.specific == 0 and c.status == "fallback_only"), "never counted as state-specific")
	var f := cell(r, "v1", {"cult": "nonmember", "relationship": "friendly"})
	check(f.status == "no_target" and f.specific == 1 and row(f, "hello").status == "shadowed", "specific line counts where it applies")


func test_zero_then_fallback() -> void:
	print("Hostile/devoted gap, then a broad fallback")
	var entries := [{"id": "member_hi", "context": "greeting", "when": {"cult": "nonmember"}, "text": "Hi."}]
	var r := DialogueCoverage.analyze(build(entries))
	var c := cell(r, "v1", {"cult": "devoted", "relationship": "hostile"})
	check(c.status == "zero" and c.variants == 0, "hostile + devoted with nothing eligible is flagged zero")
	entries.append({"id": "fallback", "context": "greeting", "text": "..."})
	r = DialogueCoverage.analyze(build(entries))
	c = cell(r, "v1", {"cult": "devoted", "relationship": "hostile"})
	check(c.status == "fallback_only", "a broad fallback makes it fallback-only, not complete (%s)" % c.status)
	var t := DialogueCoverage.analyze(build(entries + [{"id": "dh", "context": "greeting", "when": {"cult": "devoted"}, "text": "Praise."}],
		registry(), {"targets": [{"context": "greeting", "min_selectable": 3, "min_specific": 1}]}))
	check(cell(t, "v1", {"cult": "devoted", "relationship": "hostile"}).status == "below_target", "configured targets report below target")
	check(cell(r, "v1", {"cult": "nonmember", "relationship": "neutral"}).status == "no_target" and r.summary.by_status.met == 0, "no hardcoded quotas: without targets nothing reads as met")


func test_shadowing_and_invalid() -> void:
	print("Shadowing, impossible conditions, invalid references")
	var db := build([
		{"id": "general", "context": "greeting", "text": "Morning."},
		{"id": "special", "speaker": "personality:a", "context": "greeting", "priority": 5, "when": {"relationship": "friendly"}, "text": "My favourite!"},
		{"id": "never", "context": "greeting", "when": {"all": [{"cult": "devoted"}, {"cult": "nonmember"}]}, "text": "Contradiction."},
		{"id": "too_high", "context": "greeting", "when": {"relationship": ">=150"}, "text": "Impossible."},
		{"id": "buried", "context": "greeting", "priority": -1, "text": "Always outranked."},
	])
	check(db.errors.is_empty(), "valid data has no errors %s" % [db.errors])
	var r := DialogueCoverage.analyze(db)
	var a := cell(r, "v1", {"relationship": "friendly"})
	var b := cell(r, "v2", {"relationship": "friendly"})
	check(row(a, "special").status == "selectable" and row(a, "general").status == "shadowed", "high priority entry shadows the general one")
	check(row(a, "general").get("shadowed_by", []) == ["special"], "report says what shadows it")
	check(row(b, "general").status == "selectable" and row(b, "special").is_empty(), "other personality unaffected")
	var codes := warning_codes(r)
	check("impossible:never" in codes and "impossible:too_high" in codes, "impossible conditions reported")
	check("never_selectable:buried" in codes, "always-outranked entry reported")

	var bad := build([
		{"id": "dup", "context": "greeting", "text": "One."},
		{"id": "dup", "context": "greeting", "text": "Two."},
		{"id": "x1", "speaker": "personality:zzz", "context": "greeting", "text": "?"},
		{"id": "x2", "context": "farewell", "text": "?"},
		{"id": "x3", "context": "greeting", "wehn": {"cult": "devoted"}, "text": "typo"},
		{"id": "x4", "context": "greeting", "text": "?", "choices": [{"id": "go", "text": "Go", "next": "nowhere"}, {"id": "q", "text": "Q", "next": "end", "outcome": "explode"}]},
		{"id": "x5", "context": "greeting"},
	])
	var joined := "\n".join(bad.errors)
	for needle in ["duplicate id", "unknown personality", "unknown context", "unknown field \"wehn\"", "missing entry \"nowhere\"", "unknown outcome", "text must be non-empty"]:
		check(needle in joined, "error reported: %s" % needle)


func test_numeric_boundaries() -> void:
	print("Numeric boundaries and partial buckets")
	var r := DialogueCoverage.analyze(build([
		{"id": "fallback", "context": "greeting", "text": "Hey."},
		{"id": "ge30", "context": "greeting", "priority": 1, "when": {"relationship": ">=30"}, "text": "Thirty plus."},
		{"id": "ge29", "context": "greeting", "priority": 1, "when": {"relationship": ">=29"}, "text": "Twenty-nine plus."},
		{"id": "ge50", "context": "greeting", "priority": 2, "when": {"relationship": ">=50"}, "text": "Fifty plus."},
	]))
	var neutral := cell(r, "v1", {"relationship": "neutral"})
	var friendly := cell(r, "v1", {"relationship": "friendly"})
	check(row(neutral, "ge30").status == "rejected", ">=30 doesn't leak into neutral (-30..29)")
	check(row(neutral, "ge29").status == "partial", ">=29 is partial in neutral: only its top value")
	check(row(friendly, "ge50").status == "partial" and row(friendly, "ge30").status == "partial", "a 50+ line splits friendly (30..100)")
	check(friendly.variants == 1 and friendly.specific == 1, "counts are the worst case across the bucket (%d/%d)" % [friendly.variants, friendly.specific])
	check(friendly.flags.any(func(f): return "part of this cell" in f), "partial coverage is flagged")


func test_excluded_vs_unknown() -> void:
	print("Excluded versus unknown")
	var reg := registry()
	reg.exclusions = [{"when": {"cult": "devoted", "relationship": "hostile"}, "reason": "devotees adore you"}]
	reg.unknown = [{"when": {"cult": "recruited", "mood": "upset"}, "note": "recruit moods not designed"}]
	var r := DialogueCoverage.analyze(build([{"id": "hi", "context": "greeting", "when": {"mood": "calm"}, "text": "Hi."}], reg))
	var ex := cell(r, "v1", {"cult": "devoted", "relationship": "hostile"})
	check(ex.status == "excluded" and ex.note == "devotees adore you", "excluded cells carry their reason")
	var unk := cell(r, "v1", {"cult": "recruited", "mood": "upset"})
	check(unk.status == "unknown", "unknown is its own status, not a pass")
	check(r.summary.by_status.unknown > 0 and r.summary.by_status.excluded > 0, "both counted separately in the summary")
	var bad := registry()
	bad.exclusions = [{"when": {"cult": "devoted"}}]
	check(build([], bad).errors.any(func(e): return "reason" in e), "an exclusion without a reason is an error")


func test_duplicates_and_choices() -> void:
	print("Repeated text, choices and dead ends")
	var r := DialogueCoverage.analyze(build([
		{"id": "hi1", "context": "greeting", "text": "Nice weather."},
		{"id": "hi2", "context": "greeting", "text": "nice   WEATHER."},
		{"id": "ask", "context": "greeting", "priority": 1, "when": {"mood": "upset"}, "text": "Leave me alone.",
			"choices": [{"id": "why", "text": "What's wrong?", "next": "reason"}, {"id": "bye", "text": "Bye.", "next": "end", "outcome": "leave"}]},
		{"id": "reason", "when": {"relationship": ">=0"}, "text": "If you must know..."},
		{"id": "orphan", "text": "Nobody gets here."},
		{"id": "templ", "context": "greeting", "priority": -5, "text": "Hello {player_name}."},
	]))
	check("duplicate_text:hi1" in warning_codes(r) and r.corpus.unique_variants == 5, "duplicate text flagged and counted once")
	check("orphan_node:orphan" in warning_codes(r), "unreachable follow-up node flagged")
	check(r.corpus.choices == 2 and r.corpus.followup_nodes == 2 and r.corpus.templated == 1, "choices, follow-ups and templated lines counted separately")
	var hostile := cell(r, "v1", {"mood": "upset", "relationship": "hostile"})
	var friendly := cell(r, "v1", {"mood": "upset", "relationship": "friendly"})
	check(hostile.dead_choices.size() == 1 and "relationship" in hostile.dead_choices[0], "choice with no eligible continuation flagged")
	check(friendly.dead_choices.is_empty() and friendly.choices == 2, "choices available where the follow-up works")


func test_selector_repeat_limits() -> void:
	print("Runtime selector: priority, cooldown, max uses")
	var db := build([
		{"id": "first", "context": "greeting", "priority": 10, "when": {"has_met": false}, "text": "Who are you?", "repeat": {"max_uses": 1}},
		{"id": "a", "context": "greeting", "text": "A.", "repeat": {"cooldown": 1}},
		{"id": "b", "context": "greeting", "text": "B.", "repeat": {"cooldown": 1}},
	], registry(), null, {"scenarios": [{"id": "s", "speaker": "v1", "context": "greeting", "talks": 10, "seed": 3, "state": {"has_met": false}}]})
	var rng := RandomNumberGenerator.new()
	var history := []
	var state := {"has_met": false}
	for i in 6:
		history.append(DialogueSelector.pick(db, db.profile("v1"), "greeting", state, history, rng).id)
	check(history[0] == "first" and not "first" in history.slice(1), "max_uses 1 plays once, then lower priority takes over")
	var alternates := true
	for i in range(2, history.size()):
		alternates = alternates and history[i] != history[i - 1]
	check(alternates, "cooldown 1 never repeats back-to-back: %s" % [history])
	var r := DialogueCoverage.analyze(db)
	var s: Dictionary = r.scenarios[0]
	check(s.unique == 3 and s.longest_streak == 1 and s.silent == 0, "scenario reports repetition stats")
	check(row(cell(r, "v1", {"has_met": "false"}), "a").status == "shadowed", "static coverage ignores history (reported via scenarios)")


func test_extensible_and_deterministic() -> void:
	print("Extensible without code changes; deterministic")
	var entries := [{"id": "hi", "context": "greeting", "text": "Hi."}, {"id": "a_hi", "speaker": "personality:a", "context": "greeting", "when": {"cult": "devoted"}, "text": "A!"}]
	var one := JSON.stringify(DialogueCoverage.analyze(build(entries)), "", true)
	var two := JSON.stringify(DialogueCoverage.analyze(build(entries)), "", true)
	check(one == two, "identical input gives identical output")
	var base := DialogueCoverage.analyze(build(entries))
	var reg := registry()
	reg.speakers.personalities.append("c")
	reg.speakers.villagers["v3"] = {"personality": "c", "species": "elk"}
	reg.contexts["gift"] = {"axes": ["season"]}
	reg.dimensions["season"] = {"type": "enum", "values": ["spring", "winter"]}
	var more := DialogueCoverage.analyze(build(entries + [{"id": "gift_w", "context": "gift", "when": {"season": "winter"}, "text": "Warm!"}], reg))
	check(more.profiles.size() == 3 and more.contexts.has("gift") and more.dimension_coverage.gift.has("season"), "new personality, context and state show up")
	check(more.cells.size() > base.cells.size() and more.corpus.entries == 3, "new entries and cells counted")
	var sampled := DialogueCoverage.analyze(build(entries), {"max_cells": 5})
	check(not sampled.summary.complete and not sampled.incomplete.is_empty(), "bounded mode is labelled incomplete")


func test_cli() -> void:
	print("Command line: exit codes and report files")
	var godot := OS.get_executable_path()
	var project := ProjectSettings.globalize_path("res://")
	var base := OS.get_user_data_dir().path_join("dialogue_cli_test")
	var cases := {
		"ok": [[{"id": "hi", "context": "greeting", "text": "Hi."}], {"targets": []}, 0],
		"broken": [[{"id": "hi", "context": "nowhere", "text": "Hi."}], {"targets": []}, 1],
		"gated": [[{"id": "hi", "context": "greeting", "text": "Hi."}], {"targets": [{"context": "greeting", "min_selectable": 2, "gate": true}]}, 2],
	}
	for name in cases:
		var dir := base.path_join(name)
		DirAccess.make_dir_recursive_absolute(dir.path_join("entries"))
		_save(dir.path_join("registry.json"), registry())
		_save(dir.path_join("targets.json"), cases[name][1])
		_save(dir.path_join("entries/e.json"), cases[name][0])
		var out := dir.path_join("out")
		var output := []
		var code := OS.execute(godot, ["--headless", "--path", project, "-s", "res://tools/dialogue_coverage.gd", "--", "--data", dir, "--out", out], output, true)
		check(code == cases[name][2], "%s data exits %d (got %d)" % [name, cases[name][2], code])
		check(FileAccess.file_exists(out.path_join("index.html")) and FileAccess.file_exists(out.path_join("cells.csv")), "%s: report written without scenes or art" % name)


func _save(path: String, data: Variant) -> void:
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(data))
