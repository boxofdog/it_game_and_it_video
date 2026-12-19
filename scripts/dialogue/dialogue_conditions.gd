class_name DialogueConditions
extends RefCounted
## Declarative eligibility conditions, shared by the game and the coverage
## auditor so both always agree. Pure functions: no scenes, no globals.
##
## Canonical form (produced by normalize()):
##   {"all": [...]}, {"any": [...]}, {"not": cond},
##   {"dim": "relationship", "op": "ge", "value": 30}
## Ops: eq ne in not_in lt le gt ge between([lo, hi], inclusive).
##
## Authors can also write shorthand, normalized at load time:
##   {"cult": "devoted", "relationship": ">=30"}  (several keys = all of them)
##   {"cult": ["recruited", "devoted"]}           (list = any of these)
##   {"cult": "!devoted"}                          (not this value)
##   {"relationship": "friendly"}                  (a named numeric bucket)
##   {"relationship": "10..40"}, {"has_met": true}
##
## Evaluation is three-valued: a missing state field gives MISSING, which never
## counts as a match, not even under "not".

enum { FALSE, TRUE, MISSING }

const OPS := ["eq", "ne", "in", "not_in", "lt", "le", "gt", "ge", "between"]
const NUMERIC_OPS := ["lt", "le", "gt", "ge", "between"]
const ALWAYS := {"all": []}


## Turn authored data into canonical form, appending problems to `errors`.
## `dims` is the registry's dimension table.
static func normalize(raw: Variant, dims: Dictionary, errors: Array, where: String) -> Dictionary:
	if raw == null:
		return ALWAYS.duplicate(true)
	if raw is Array:
		var parts := []
		for item in raw:
			parts.append(normalize(item, dims, errors, where))
		return {"all": parts}
	if not raw is Dictionary:
		errors.append("%s: condition must be an object or list, got %s" % [where, raw])
		return ALWAYS.duplicate(true)
	var d: Dictionary = raw
	for group in ["all", "any"]:
		if d.has(group):
			if d.size() != 1 or not d[group] is Array:
				errors.append("%s: \"%s\" must be the only key and hold a list" % [where, group])
				return ALWAYS.duplicate(true)
			var parts := []
			for item in d[group]:
				parts.append(normalize(item, dims, errors, where))
			return {group: parts}
	if d.has("not"):
		if d.size() != 1:
			errors.append("%s: \"not\" must be the only key" % where)
		return {"not": normalize(d["not"], dims, errors, where)}
	if d.has("dim"):
		return _explicit_leaf(d, dims, errors, where)
	# Shorthand: {dim: spec, ...}
	var leaves := []
	for key in d.keys():
		leaves.append(_shorthand(String(key), d[key], dims, errors, where))
	return leaves[0] if leaves.size() == 1 else {"all": leaves}


static func _explicit_leaf(d: Dictionary, dims: Dictionary, errors: Array, where: String) -> Dictionary:
	var dim := String(d.get("dim", ""))
	var op := String(d.get("op", "eq"))
	if not dims.has(dim):
		errors.append("%s: unknown state dimension \"%s\"" % [where, dim])
		return ALWAYS.duplicate(true)
	if not op in OPS:
		errors.append("%s: unknown operator \"%s\"" % [where, op])
		return ALWAYS.duplicate(true)
	var leaf := {"dim": dim, "op": op, "value": d.get("value")}
	_check_leaf(leaf, dims[dim], errors, where)
	return leaf


static func _shorthand(dim: String, spec: Variant, dims: Dictionary, errors: Array, where: String) -> Dictionary:
	if not dims.has(dim):
		errors.append("%s: unknown state dimension \"%s\"" % [where, dim])
		return ALWAYS.duplicate(true)
	var def: Dictionary = dims[dim]
	var type := String(def.get("type", ""))
	var leaf := {}
	match type:
		"enum":
			if spec is Array:
				leaf = {"dim": dim, "op": "in", "value": spec}
			elif spec is String and spec.begins_with("!"):
				leaf = {"dim": dim, "op": "ne", "value": spec.substr(1)}
			else:
				leaf = {"dim": dim, "op": "eq", "value": spec}
		"bool":
			leaf = {"dim": dim, "op": "eq", "value": spec}
		"number":
			if spec is Array:
				var parts := []
				for s in spec:
					parts.append(_shorthand(dim, s, dims, errors, where))
				return {"any": parts}
			leaf = _number_shorthand(dim, spec, def, errors, where)
			if leaf.is_empty():
				return ALWAYS.duplicate(true)
		_:
			errors.append("%s: dimension \"%s\" has unknown type" % [where, dim])
			return ALWAYS.duplicate(true)
	_check_leaf(leaf, def, errors, where)
	return leaf


static func _number_shorthand(dim: String, spec: Variant, def: Dictionary, errors: Array, where: String) -> Dictionary:
	if spec is float or spec is int:
		return {"dim": dim, "op": "eq", "value": float(spec)}
	if not spec is String:
		errors.append("%s: can't read \"%s\" condition %s" % [where, dim, spec])
		return {}
	var s := String(spec).strip_edges()
	var buckets: Dictionary = def.get("buckets", {})
	if buckets.has(s):
		return {"dim": dim, "op": "between", "value": [float(buckets[s][0]), float(buckets[s][1])]}
	if ".." in s:
		var ends := s.split("..")
		if ends.size() == 2 and ends[0].strip_edges().is_valid_float() and ends[1].strip_edges().is_valid_float():
			return {"dim": dim, "op": "between", "value": [ends[0].to_float(), ends[1].to_float()]}
	for prefix in [[">=", "ge"], ["<=", "le"], ["==", "eq"], ["!=", "ne"], [">", "gt"], ["<", "lt"]]:
		if s.begins_with(prefix[0]) and s.substr(prefix[0].length()).strip_edges().is_valid_float():
			return {"dim": dim, "op": prefix[1], "value": s.substr(prefix[0].length()).to_float()}
	errors.append("%s: \"%s\" is not a bucket of %s (%s) or a comparison like \">=30\"" % [where, s, dim, ", ".join(buckets.keys())])
	return {}


static func _check_leaf(leaf: Dictionary, def: Dictionary, errors: Array, where: String) -> void:
	var type := String(def.get("type", ""))
	var op: String = leaf.op
	var value: Variant = leaf.value
	var label := "%s: %s %s" % [where, leaf.dim, op]
	if op in NUMERIC_OPS and type != "number":
		errors.append("%s: comparison on non-numeric dimension" % label)
	elif op == "between" and not (value is Array and value.size() == 2 and (value[0] is float or value[0] is int) and (value[1] is float or value[1] is int)):
		errors.append("%s: needs [low, high]" % label)
	elif op in ["in", "not_in"] and not value is Array:
		errors.append("%s: needs a list" % label)
	else:
		var values: Array = value if value is Array and op in ["in", "not_in"] else [value]
		for v in values:
			match type:
				"enum":
					if not v in def.get("values", []):
						errors.append("%s: \"%s\" is not one of %s" % [label, v, def.get("values", [])])
				"bool":
					if not v is bool:
						errors.append("%s: needs true or false" % label)
				"number":
					if op != "between" and not (v is float or v is int):
						errors.append("%s: needs a number" % label)


## TRUE, FALSE or MISSING.
static func evaluate(cond: Dictionary, state: Dictionary) -> int:
	if cond.has("all"):
		var missing := false
		for c in cond.all:
			var r := evaluate(c, state)
			if r == FALSE:
				return FALSE
			missing = missing or r == MISSING
		return MISSING if missing else TRUE
	if cond.has("any"):
		var missing := false
		for c in cond.any:
			var r := evaluate(c, state)
			if r == TRUE:
				return TRUE
			missing = missing or r == MISSING
		return MISSING if missing else FALSE
	if cond.has("not"):
		var r := evaluate(cond["not"], state)
		return MISSING if r == MISSING else (FALSE if r == TRUE else TRUE)
	if not state.has(cond.dim):
		return MISSING
	return TRUE if _compare(state[cond.dim], cond.op, cond.value) else FALSE


static func matches(cond: Dictionary, state: Dictionary) -> bool:
	return evaluate(cond, state) == TRUE


static func _compare(v: Variant, op: String, value: Variant) -> bool:
	match op:
		"eq": return v == value
		"ne": return v != value
		"in": return value.has(v)
		"not_in": return not value.has(v)
		"lt": return v < value
		"le": return v <= value
		"gt": return v > value
		"ge": return v >= value
		"between": return v >= value[0] and v <= value[1]
	return false


## Why a condition isn't TRUE for this state (empty string if it is).
static func explain(cond: Dictionary, state: Dictionary) -> String:
	var r := evaluate(cond, state)
	if r == TRUE:
		return ""
	if cond.has("all"):
		for c in cond.all:
			if evaluate(c, state) != TRUE:
				return explain(c, state)
	if cond.has("any"):
		var why := []
		for c in cond.any:
			why.append(explain(c, state))
		return "none of: " + "; ".join(why)
	if cond.has("not"):
		return "missing field under NOT (%s)" % describe(cond["not"]) if r == MISSING else "excluded by NOT (%s)" % describe(cond["not"])
	if r == MISSING:
		return "missing state field \"%s\"" % cond.dim
	return "%s is %s, needs %s" % [cond.dim, _fmt(state[cond.dim]), describe(cond).trim_prefix(cond.dim + " ")]


const OP_SYMBOLS := {"eq": "=", "ne": "≠", "lt": "<", "le": "<=", "gt": ">", "ge": ">=", "in": "in", "not_in": "not in"}
const THRESHOLD_OPS := ["lt", "le", "gt", "ge", "between", "eq", "ne"]


## Human-readable form, e.g. "relationship >= 30 and cult = devoted".
static func describe(cond: Dictionary) -> String:
	if cond.has("all"):
		if cond.all.is_empty():
			return "always"
		return " and ".join(cond.all.map(func(c): return _wrap(c)))
	if cond.has("any"):
		return " or ".join(cond.any.map(func(c): return _wrap(c)))
	if cond.has("not"):
		return "not " + _wrap(cond["not"])
	if cond.op == "between":
		return "%s %s..%s" % [cond.dim, _fmt(cond.value[0]), _fmt(cond.value[1])]
	return "%s %s %s" % [cond.dim, OP_SYMBOLS[cond.op], _fmt(cond.value)]


static func _wrap(c: Dictionary) -> String:
	var s := describe(c)
	return "(%s)" % s if (c.has("all") and c.all.size() > 1) or (c.has("any") and c.any.size() > 1) else s


static func _fmt(v: Variant) -> String:
	if v is float and v == floorf(v):
		return str(int(v))
	if v is Array:
		return "[" + ", ".join(v.map(func(x): return _fmt(x))) + "]"
	return str(v)


## Every dimension the condition looks at.
static func referenced_dims(cond: Dictionary, out: Dictionary = {}) -> Dictionary:
	for key in ["all", "any"]:
		if cond.has(key):
			for c in cond[key]:
				referenced_dims(c, out)
	if cond.has("not"):
		referenced_dims(cond["not"], out)
	if cond.has("dim"):
		out[cond.dim] = true
	return out


## Numbers each numeric dimension is compared against: {dim: [values]}.
static func thresholds(cond: Dictionary, out: Dictionary = {}) -> Dictionary:
	for key in ["all", "any"]:
		if cond.has(key):
			for c in cond[key]:
				thresholds(c, out)
	if cond.has("not"):
		thresholds(cond["not"], out)
	if cond.has("dim") and cond.op in THRESHOLD_OPS and (cond.value is float or cond.value is int or cond.op == "between"):
		var list: Array = out.get_or_add(cond.dim, [])
		for v in (cond.value if cond.op == "between" else [cond.value]):
			list.append(float(v))
	return out
