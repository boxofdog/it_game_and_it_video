class_name DialogueCoverage
extends RefCounted
## Offline dialogue coverage analysis (spec: docs/DIALOGUE_COVERAGE.md).
## For every context x speaker x feasible state combination, works out what the
## game's real selection policy (DialogueSelector) could say, and flags thin,
## fallback-only and broken spots. Output is plain data for the report.
##
## Number dimensions are expanded per bucket, sampled at the bucket ends and
## either side of every condition threshold inside it, so an entry that only
## covers part of a bucket is reported as partial rather than as covering it.
## Dimensions no entry/rule/axis in a context refers to can't change
## eligibility there, so they are collapsed ("any") instead of expanded.

const STATUS_ORDER := ["excluded", "unknown", "zero", "fallback_only", "below_target", "no_target", "met"]

var db: DialogueDatabase
var max_cells := 50000
var seed_value := 1

var _entry_stats: Dictionary = {}


static func analyze(database: DialogueDatabase, options: Dictionary = {}) -> Dictionary:
	var c := DialogueCoverage.new()
	c.db = database
	c.max_cells = int(options.get("max_cells", 50000))
	c.seed_value = int(options.get("seed", 1))
	return c._run()


func _run() -> Dictionary:
	var report := {"cells": [], "contexts": {}, "incomplete": [], "warnings": [], "errors": db.errors.duplicate()}
	for e in db.entries:
		_entry_stats[e.id] = {"eligible_cells": 0, "selectable_cells": 0, "partial_cells": 0, "shadowed_by": {}}
	var context_names := db.contexts.keys()
	context_names.sort()
	for context in context_names:
		report.contexts[context] = _analyze_context(context, report)
	report.entries = _entry_table()
	report.dimensions = _dimension_table()
	report.profiles = db.profiles
	report.corpus = _corpus_totals()
	report.dimension_coverage = _dimension_coverage(report)
	report.scenarios = _run_scenarios()
	report.warnings.append_array(_entry_warnings())
	report.summary = _summary(report)
	return report


# --- per context --------------------------------------------------------------

func _analyze_context(context: String, report: Dictionary) -> Dictionary:
	var ctx_entries := db.entries_for_context(context)
	var relevant := {}
	var thresholds := {}
	for axis in db.contexts[context].get("axes", []):
		relevant[axis] = true
	for e in ctx_entries:
		DialogueConditions.referenced_dims(e.when, relevant)
		DialogueConditions.thresholds(e.when, thresholds)
		for ch in e.choices:
			DialogueConditions.referenced_dims(ch.when, relevant)
			DialogueConditions.thresholds(ch.when, thresholds)
			if db.by_id.has(ch.next):
				DialogueConditions.referenced_dims(db.by_id[ch.next].when, relevant)
				DialogueConditions.thresholds(db.by_id[ch.next].when, thresholds)
	for rule in db.exclusions + db.unknowns:
		var rule_dims := DialogueConditions.referenced_dims(rule.when)
		if rule_dims.keys().all(func(d): return _applies(d, context)):
			relevant.merge(rule_dims)
			DialogueConditions.thresholds(rule.when, thresholds)
	var dims := relevant.keys().filter(func(d): return db.dims.has(d) and _applies(d, context))
	dims.sort()

	# Each dimension's cell labels, and the concrete values sampled per label.
	var labels := {}
	var samples := {}
	for d in dims:
		var def: Dictionary = db.dims[d]
		labels[d] = []
		samples[d] = {}
		if def.type == "number":
			for b in def.bucket_order:
				var lo := float(def.buckets[b][0])
				var hi := float(def.buckets[b][1])
				var pts := {lo: true, hi: true}
				for t in thresholds.get(d, []):
					for p in [t - def.step, t, t + def.step]:
						if p >= lo and p <= hi:
							pts[p] = true
				var sorted := pts.keys()
				sorted.sort()
				labels[d].append(b)
				samples[d][b] = sorted
		else:
			for v in def.values:
				labels[d].append(str(v))
				samples[d][str(v)] = [v]

	var combos := _cartesian(dims.map(func(d): return labels[d]))
	var complete := true
	var total := combos.size() * db.profiles.size()
	if total > max_cells:
		complete = false
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var keep := maxi(max_cells / maxi(db.profiles.size(), 1), 1)
		var picked := {}
		while picked.size() < mini(keep, combos.size()):
			picked[rng.randi_range(0, combos.size() - 1)] = true
		var idx := picked.keys()
		idx.sort()
		combos = idx.map(func(i): return combos[i])
		report.incomplete.append("%s: sampled %d of %d state combinations per speaker" % [context, combos.size(), total / maxi(db.profiles.size(), 1)])

	for profile in db.profiles:
		var candidates := ctx_entries.filter(func(e): return DialogueSelector.speaker_matches(e, profile))
		for combo in combos:
			report.cells.append(_analyze_cell(context, profile, dims, combo, samples, candidates))
	return {"dims": dims, "labels": labels, "axes": db.contexts[context].get("axes", []), "complete": complete,
		"description": db.contexts[context].get("description", ""), "entries": ctx_entries.size()}


func _applies(dim: String, context: String) -> bool:
	var allowed: Array = db.dims.get(dim, {}).get("contexts", [])
	return allowed.is_empty() or context in allowed


func _analyze_cell(context: String, profile: Dictionary, dims: Array, combo: Array, samples: Dictionary, candidates: Array) -> Dictionary:
	var state_labels := {}
	var value_lists := []
	for i in dims.size():
		state_labels[dims[i]] = combo[i]
		value_lists.append(samples[dims[i]][combo[i]])
	var cell := {"id": "%s|%s|%s" % [context, profile.id, ",".join(combo)], "context": context, "speaker": profile.id,
		"state": state_labels, "flags": [], "entries": [], "selectable": 0, "partial": 0, "specific": 0, "generic": 0,
		"variants": 0, "choices": 0, "dead_choices": [], "status": "", "note": "", "target": {}}

	# Concrete states to test, minus excluded ones.
	var points := []
	var excluded_reason := ""
	var unknown_reason := ""
	for values in _cartesian(value_lists):
		var state := {}
		for i in dims.size():
			state[dims[i]] = values[i]
		var rule := _first_rule(db.exclusions, state)
		if not rule.is_empty():
			excluded_reason = rule.reason
			continue
		var unk := _first_rule(db.unknowns, state)
		if not unk.is_empty():
			unknown_reason = unk.reason
		points.append(state)
	if points.is_empty():
		cell.status = "excluded"
		cell.note = excluded_reason
		return cell
	if excluded_reason != "":
		cell.flags.append("partly excluded: " + excluded_reason)

	# Run the real selection policy at every point. Counts are the worst case
	# across the cell's sampled points.
	var per_entry := {}
	for e in candidates:
		per_entry[e.id] = {"eligible": 0, "top": 0, "why": "", "shadowed_by": {}}
	var min_variants := INF
	var min_specific := INF
	var min_generic := INF
	for state in points:
		var elig := candidates.filter(func(e): return DialogueConditions.matches(e.when, state))
		var top := DialogueSelector.top_tier(elig)
		var top_ids := {}
		var texts := {}
		var specific := 0
		for t in top:
			top_ids[t.id] = true
			texts[t.text_key] = true
			specific += 0 if t.state_dims.is_empty() else 1
		min_variants = minf(min_variants, texts.size())
		min_specific = minf(min_specific, specific)
		min_generic = minf(min_generic, top.size() - specific)
		var elig_ids := {}
		for e in elig:
			elig_ids[e.id] = true
		for e in candidates:
			var s: Dictionary = per_entry[e.id]
			if elig_ids.has(e.id):
				s.eligible += 1
				if top_ids.has(e.id):
					s.top += 1
				else:
					s.shadowed_by.merge(top_ids)
			elif s.why == "":
				s.why = DialogueConditions.explain(e.when, state)

	var n := points.size()
	var selectable_entries := []
	for e in candidates:
		var s: Dictionary = per_entry[e.id]
		var status := "rejected"
		if s.top == n:
			status = "selectable"
		elif s.top > 0:
			status = "partial"
		elif s.eligible > 0:
			status = "shadowed"
		var row := {"id": e.id, "status": status, "specific": not e.state_dims.is_empty()}
		if status == "rejected":
			row.why = s.why
		elif s.top < n:
			row.why = "only part of this cell" if s.eligible < n else "outranked in part of this cell"
		if not s.shadowed_by.is_empty():
			row.shadowed_by = s.shadowed_by.keys()
		cell.entries.append(row)
		var stats: Dictionary = _entry_stats[e.id]
		if s.eligible > 0:
			stats.eligible_cells += 1
		stats.shadowed_by.merge(s.shadowed_by)
		if status == "selectable":
			stats.selectable_cells += 1
			selectable_entries.append(e)
		elif status == "partial":
			stats.partial_cells += 1
			cell.partial += 1
	cell.selectable = selectable_entries.size()
	cell.variants = int(min_variants)
	cell.specific = int(min_specific)
	cell.generic = int(min_generic)
	if cell.partial > 0:
		cell.flags.append("%d entr%s cover only part of this cell (counts are the worst case)" % [cell.partial, "y" if cell.partial == 1 else "ies"])
	var all_texts := {}
	for e in selectable_entries:
		all_texts[e.text_key] = true
	if all_texts.size() < selectable_entries.size():
		cell.flags.append("duplicate text among selectable entries")

	# Choices: available everywhere in the cell, and do they lead anywhere?
	for e in candidates.filter(func(x): return per_entry[x.id].top > 0):
		for ch in e.choices:
			var where_ok := points.filter(func(st): return DialogueConditions.matches(ch.when, st))
			if where_ok.size() == n:
				cell.choices += 1
			if ch.next != "end" and db.by_id.has(ch.next):
				var nxt: Dictionary = db.by_id[ch.next]
				for st in where_ok:
					if not DialogueConditions.matches(nxt.when, st) or not DialogueSelector.speaker_matches(nxt, profile):
						cell.dead_choices.append("%s/%s -> %s: %s" % [e.id, ch.id, ch.next, DialogueConditions.explain(nxt.when, st) if DialogueSelector.speaker_matches(nxt, profile) else "wrong speaker"])
						break
	if not cell.dead_choices.is_empty():
		cell.flags.append("choice with no eligible continuation")

	# Status.
	var target := _target_for(context, profile)
	cell.target = target
	if unknown_reason != "":
		cell.status = "unknown"
		cell.note = unknown_reason
	elif cell.variants == 0:
		cell.status = "zero"
	elif cell.specific == 0:
		cell.status = "fallback_only"
	elif target.is_empty():
		cell.status = "no_target"
	elif cell.variants < target.min_selectable or cell.specific < target.min_specific:
		cell.status = "below_target"
	else:
		cell.status = "met"
	return cell


func _first_rule(rules: Array, state: Dictionary) -> Dictionary:
	for rule in rules:
		if DialogueConditions.matches(rule.when, state):
			return rule
	return {}


func _target_for(context: String, profile: Dictionary) -> Dictionary:
	var best := {}
	var best_rank := -1
	for t in db.targets:
		if t.context != "any" and t.context != context:
			continue
		var rank := 0
		if t.speaker.scope != "any":
			var fake := {"speaker": t.speaker}
			if not DialogueSelector.speaker_matches(fake, profile):
				continue
			rank = 1 + DialogueDatabase.SCOPE_RANK[t.speaker.scope]
		rank = rank * 2 + (1 if t.context != "any" else 0)
		if rank > best_rank:
			best = t
			best_rank = rank
	return best


static func _cartesian(lists: Array) -> Array:
	var out := [[]]
	for list in lists:
		var next := []
		for prefix in out:
			for item in list:
				next.append(prefix + [item])
		out = next
	return out


# --- whole-corpus tables ------------------------------------------------------

func _entry_table() -> Array:
	var out := []
	for e in db.entries:
		var s: Dictionary = _entry_stats[e.id]
		out.append({"id": e.id, "source": e.source, "speaker": e.speaker.scope + ("" if e.speaker.id == "" else ":" + e.speaker.id),
			"context": e.context, "condition": DialogueConditions.describe(e.when), "state_dims": e.state_dims,
			"priority": e.priority, "weight": e.weight, "repeat": e.repeat, "lines": e.lines, "words": e.words,
			"templated": e.templated, "choices": e.choices.map(func(c): return {"id": c.id, "text": c.text, "next": c.next,
				"outcome": c.outcome, "condition": DialogueConditions.describe(c.when)}),
			"eligible_cells": s.eligible_cells, "selectable_cells": s.selectable_cells, "partial_cells": s.partial_cells,
			"shadowed_by": s.shadowed_by.keys()})
	return out


func _dimension_table() -> Dictionary:
	var out := {}
	for d in db.dims:
		var def: Dictionary = db.dims[d]
		out[d] = {"type": def.type, "labels": def.bucket_order if def.type == "number" else def.values.map(func(v): return str(v)),
			"contexts": def.get("contexts", []), "buckets": def.get("buckets", {})}
	return out


func _corpus_totals() -> Dictionary:
	var texts := {}
	var words := 0
	var dupes := {}
	var choices := 0
	var templated := 0
	var followups := 0
	for e in db.entries:
		if texts.has(e.text_key):
			dupes.get_or_add(e.text_key, [texts[e.text_key]]).append(e.id)
		else:
			texts[e.text_key] = e.id
			words += e.words
		choices += e.choices.size()
		templated += 1 if e.templated else 0
		followups += 1 if e.context == "" else 0
	return {"entries": db.entries.size(), "conversation_starters": db.entries.size() - followups, "followup_nodes": followups,
		"unique_variants": texts.size(), "unique_words": words, "choices": choices, "templated": templated,
		"duplicate_groups": dupes.values()}


## Per context and dimension value: how many entries are written specifically
## for it, and how many cells with that value have no such entry selectable.
func _dimension_coverage(report: Dictionary) -> Dictionary:
	var out := {}
	var entry_by_id := db.by_id
	for context in report.contexts:
		var info: Dictionary = report.contexts[context]
		var per_dim := {}
		for d in info.dims:
			per_dim[d] = {}
			for label in info.labels[d]:
				per_dim[d][label] = {"entries": {}, "cells": 0, "cells_without": 0}
		for cell in report.cells:
			if cell.context != context or cell.status == "excluded":
				continue
			for d in info.dims:
				var slot: Dictionary = per_dim[d][cell.state[d]]
				slot.cells += 1
				var has := false
				for row in cell.entries:
					if row.status in ["selectable", "partial"] and d in entry_by_id[row.id].state_dims:
						slot.entries[row.id] = true
						has = has or row.status == "selectable"
				if not has:
					slot.cells_without += 1
		for d in per_dim:
			for label in per_dim[d]:
				per_dim[d][label].entries = per_dim[d][label].entries.size()
		out[context] = per_dim
	return out


func _entry_warnings() -> Array:
	var out := []
	var referenced := {}
	for e in db.entries:
		for c in e.choices:
			referenced[c.next] = true
	for e in db.entries:
		var s: Dictionary = _entry_stats[e.id]
		if e.context == "":
			if not referenced.has(e.id):
				out.append({"code": "orphan_node", "id": e.id, "message": "follow-up node no choice leads to"})
			continue
		if not db.profiles.any(func(p): return DialogueSelector.speaker_matches(e, p)):
			out.append({"code": "no_speaker", "id": e.id, "message": "no villager matches speaker %s:%s" % [e.speaker.scope, e.speaker.id]})
		elif s.eligible_cells == 0:
			out.append({"code": "impossible", "id": e.id, "message": "conditions never true in any feasible state (%s)" % DialogueConditions.describe(e.when)})
		elif s.selectable_cells == 0 and s.partial_cells == 0:
			out.append({"code": "never_selectable", "id": e.id, "message": "always outranked by: %s" % ", ".join(s.shadowed_by.keys())})
	for group in _corpus_totals().duplicate_groups:
		out.append({"code": "duplicate_text", "id": group[0], "message": "same text as: %s" % ", ".join(group.slice(1))})
	return out


## Repetition: simulate talking to someone over and over with the runtime picker.
func _run_scenarios() -> Array:
	var out := []
	for s in db.scenarios:
		var profile := db.profile(String(s.get("speaker", "")))
		if profile.is_empty():
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = int(s.get("seed", 1))
		var history := []
		var silent := 0
		var counts := {}
		var streak := 1
		var longest := 0
		for i in int(s.get("talks", 20)):
			var e := DialogueSelector.pick(db, profile, String(s.get("context", "")), s.get("state", {}), history, rng)
			if e.is_empty():
				silent += 1
				history.append("")
				continue
			streak = streak + 1 if not history.is_empty() and history[-1] == e.id else 1
			longest = maxi(longest, streak)
			counts[e.id] = counts.get(e.id, 0) + 1
			history.append(e.id)
		var said := history.filter(func(h): return h != "").size()
		out.append({"id": s.get("id", ""), "speaker": profile.id, "context": s.get("context", ""), "state": s.get("state", {}),
			"talks": history.size(), "unique": counts.size(), "silent": silent, "counts": counts, "longest_streak": longest,
			"repeats_per_line": snappedf(float(said) / maxi(counts.size(), 1), 0.01), "sequence": history})
	return out


func _summary(report: Dictionary) -> Dictionary:
	var by_status := {}
	for s in STATUS_ORDER:
		by_status[s] = 0
	var gate_failures := 0
	for cell in report.cells:
		by_status[cell.status] += 1
		if not cell.target.is_empty() and cell.target.gate and cell.status in ["zero", "fallback_only", "below_target"]:
			gate_failures += 1
	return {"cells": report.cells.size(), "by_status": by_status, "errors": report.errors.size(),
		"warnings": report.warnings.size(), "gate_failures": gate_failures, "complete": report.incomplete.is_empty()}
