extends SceneTree
## Dialogue coverage auditor (TEXT-06). Reads dialogue data, writes a
## read-only HTML report plus JSON and CSV. No scenes or art needed.
##
##   godot --headless --path . -s res://tools/dialogue_coverage.gd
##   ... -- --data res://data/dialogue --out reports/dialogue_coverage --max-cells 50000
##
## Exit codes: 0 ok (sparse coverage is advisory), 1 data errors,
## 2 a target marked "gate" is not met.

const TEMPLATE := "res://tools/dialogue_coverage/report_template.html"


func _initialize() -> void:
	var args := {"data": "res://data/dialogue", "out": "res://reports/dialogue_coverage", "max-cells": "50000", "seed": "1"}
	var raw := OS.get_cmdline_user_args()
	for i in raw.size():
		if raw[i].begins_with("--") and i + 1 < raw.size():
			args[raw[i].substr(2)] = raw[i + 1]
	quit(run(args))


static func run(args: Dictionary) -> int:
	var db := DialogueDatabase.load_dir(_res(args.data))
	var report := DialogueCoverage.analyze(db, {"max_cells": int(args.get("max-cells", 50000)), "seed": int(args.get("seed", 1))})
	var out := ProjectSettings.globalize_path(_res(args.out))
	DirAccess.make_dir_recursive_absolute(out)
	_write(out.path_join(".gdignore"), "")  # keep Godot from importing reports
	var json := JSON.stringify(report, " ", true)
	_write(out.path_join("report.json"), json)
	_write(out.path_join("cells.csv"), to_csv(report))
	var html := FileAccess.get_file_as_string(TEMPLATE).replace("/*__REPORT_DATA__*/null", JSON.stringify(report, "", true).replace("</", "<\\/"))
	_write(out.path_join("index.html"), html)

	var s: Dictionary = report.summary
	print("Dialogue coverage: %d entries, %d unique variants, %d cells" % [report.corpus.conversation_starters, report.corpus.unique_variants, s.cells])
	print("  " + ", ".join(s.by_status.keys().map(func(k): return "%s %d" % [k, s.by_status[k]])))
	for e in report.errors:
		print("  ERROR " + e)
	for w in report.warnings:
		print("  warning %s %s: %s" % [w.code, w.id, w.message])
	for n in report.incomplete:
		print("  INCOMPLETE " + n)
	print("  report: " + out.path_join("index.html"))
	if not report.errors.is_empty():
		return 1
	return 2 if s.gate_failures > 0 else 0


static func to_csv(report: Dictionary) -> String:
	var rows := ["context,speaker,state,status,unique,specific,generic,partial,choices,flags,note"]
	for c in report.cells:
		var state := "; ".join(c.state.keys().map(func(k): return "%s=%s" % [k, c.state[k]]))
		var fields := [c.context, c.speaker, state, c.status, c.variants, c.specific, c.generic, c.partial, c.choices, "; ".join(c.flags + c.dead_choices), c.note]
		rows.append(",".join(fields.map(func(f): return "\"%s\"" % str(f).replace("\"", "\"\""))))
	return "\n".join(rows) + "\n"


static func _res(path: String) -> String:
	return path if path.begins_with("res://") or path.begins_with("user://") or path.is_absolute_path() else "res://" + path


static func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
