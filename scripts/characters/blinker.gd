class_name Blinker
extends Node
## Blinks a character's eyes. Any mesh under the character (the parent node)
## with a blend shape named "blink" (eyes shut; see assets/models/README.md)
## is blinked, all together: the player's eyes, a villager's orb head, or an
## animal head mounted later (call refresh() after mounting; mount() does).
## Every few seconds a blink, now and then a double one; blink() blinks now
## (the visual does on sudden head whips) and close_eyes() screws them shut
## for a while (a sneeze). `scowl` drives a "scowl" blend shape too, where a
## mesh has one (angry eyes: the lids slant down toward the nose), and
## `cheery` a "cheery" one (smiling eyes: folded up into happy crescents) and
## `annoyed` an "annoyed" one (a flat lid: brow furrowed) and `subjugated` a
## "subjugated" one (white eyes with purple outlines). Nobody blinks
## while an emotion shows (owner request): a blink would break the look, so
## blinks wait until the face is plain again (one already under way finishes;
## close_eyes() still shuts them, it's not a blink).

const SHAPE := &"blink"
const SCOWL_SHAPE := &"scowl"
const CHEERY_SHAPE := &"cheery"
const ANNOYED_SHAPE := &"annoyed"
const SUBJUGATED_SHAPE := &"subjugated"
const SPIN_SHAPE := &"spin_smear"
const WINCE_SHAPE := &"sub_wince"
const SUB_BLINK_SHAPE := &"sub_blink"  # the subjugated eyes shut

## How far the eyes trail around the ball during a forced spin (0 .. 1).
var spin_smear := 0.0
## Original eye pills sliding apart before the transformation.
var splay := 0.0

## Seconds between blinks (picked at random in this range), and the chance a
## blink comes as a quick double.
@export var every := Vector2(2.5, 6.0)
@export_range(0.0, 1.0) var double_chance := 0.2
## Seconds to shut, stay shut and open again (opening is the slower part).
@export var close_time := 0.06
@export var hold_time := 0.05
@export var open_time := 0.12

## Subjugated, one eye twitches half-closed from the bottom (the "sub_wince"
## key) every `wince_every` seconds (picked at random in this range): shut
## over `wince_close`, held `wince_hold`, open over `wince_open` (proposal).
@export var wince_every := Vector2(3.0, 8.0)
@export var wince_close := 0.05
@export var wince_hold := 0.12
@export var wince_open := 0.18
## How far that eye is twitched shut now (0..1), and twitches so far (for tests).
var wince := 0.0
var winces := 0
var _wince_wait := 0.0
var _wince_t := -1.0

## Minimum closure driven by a facial expression. A full blink can still overlap it.
var squint := 0.0
## How angry the eyes look (0 .. 1), on meshes with a "scowl" shape.
var scowl := 0.0
## How happy the eyes look (0 .. 1), on meshes with a "cheery" shape.
var cheery := 0.0
## How annoyed the eyes look (0 .. 1), on meshes with an "annoyed" shape.
var annoyed := 0.0
## How beaten down the eyes look (0 .. 1), on meshes with a "subjugated" shape.
var subjugated := 0.0
## How shut the eyes are now (0 open .. 1 shut).
var amount := 0.0
## Blinks so far (for tests).
var count := 0

var _meshes: Array = []  # [MeshInstance3D, blink shape index, scowl, cheery, annoyed and subjugated shape indices or -1]
var _wait := 0.0
var _t := -1.0  # time into the current blink, or < 0 between blinks
var _hold := 0.0  # extra time to stay shut (close_eyes)
var _again := false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_wait = _rng.randf_range(every.x, every.y)
	_wince_wait = _rng.randf_range(wince_every.x, wince_every.y)
	refresh.call_deferred()


## Find the blinkable meshes again (after a head or part is mounted).
func refresh() -> void:
	_meshes.clear()
	var root := get_parent()
	if root == null:
		return
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		var idx := mesh.find_blend_shape_by_name(SHAPE)
		if idx >= 0:
			_meshes.append([mesh, idx, mesh.find_blend_shape_by_name(SCOWL_SHAPE),
				mesh.find_blend_shape_by_name(CHEERY_SHAPE), mesh.find_blend_shape_by_name(ANNOYED_SHAPE),
				mesh.find_blend_shape_by_name(SUBJUGATED_SHAPE), mesh.find_blend_shape_by_name(SPIN_SHAPE),
				mesh.find_blend_shape_by_name(WINCE_SHAPE), mesh.find_blend_shape_by_name(&"splay"),
				mesh.find_blend_shape_by_name(&"spin_ring"), mesh.find_blend_shape_by_name(SUB_BLINK_SHAPE)])


## Hold off natural blinks during expressions and forced eye smears.
func emoting() -> bool:
	return splay > 0.0 or spin_smear > 0.0 or scowl > 0.0 or cheery > 0.0 or annoyed > 0.0 or subjugated > 0.0


## True if the character has anything to blink.
func can_blink() -> bool:
	return not _meshes.is_empty()


## Blink now (unless already mid-blink, or emoting and not `forced`). The
## subjugated eyes blink too (sub_blink), but only when forced.
func blink(forced := false) -> void:
	if _t < 0.0 and (forced or not emoting()):
		_t = 0.0
		count += 1


## Shut the eyes now and keep them shut for `seconds`, then open.
func close_eyes(seconds: float) -> void:
	if _t < 0.0 or _t > close_time:
		_t = 0.0 if _t < 0.0 else minf(_t, close_time)
		if _t == 0.0:
			count += 1
	_hold = maxf(_hold, seconds)
	_again = false  # no double blink straight after


func _process(delta: float) -> void:
	amount = squint
	if _t < 0.0 and squint == 0.0 and not emoting():
		_wait -= delta
		if _wait <= 0.0:
			blink()
			_again = _rng.randf() < double_chance
			_wait = _rng.randf_range(every.x, every.y)
	if _t >= 0.0:
		_t += delta
		var shut_until := close_time + hold_time + _hold
		if _t < close_time:
			amount = smoothstep(0.0, 1.0, _t / close_time)
		elif _t < shut_until:
			amount = 1.0
		elif _t < shut_until + open_time:
			amount = 1.0 - smoothstep(0.0, 1.0, (_t - shut_until) / open_time)
		else:
			amount = 0.0
			_t = -1.0
			_hold = 0.0
			if _again and not emoting():  # a quick second blink
				_again = false
				_t = 0.0
				count += 1
		amount = maxf(amount, squint)
	_update_wince(delta)
	_apply()


## The subjugated eye's twitch: only once the subjugated eyes are fully out
## (not mid-spin), now and then at random.
func _update_wince(delta: float) -> void:
	var showing := subjugated * (1.0 - spin_smear)
	if _wince_t < 0.0:
		wince = 0.0
		if showing >= 0.99:
			_wince_wait -= delta
			if _wince_wait <= 0.0:
				_wince_t = 0.0
				winces += 1
				_wince_wait = _rng.randf_range(wince_every.x, wince_every.y)
		return
	_wince_t += delta
	var t := _wince_t
	if t < wince_close:
		wince = smoothstep(0.0, 1.0, t / wince_close)
	elif t < wince_close + wince_hold:
		wince = 1.0
	elif t < wince_close + wince_hold + wince_open:
		wince = 1.0 - smoothstep(0.0, 1.0, (t - wince_close - wince_hold) / wince_open)
	else:
		wince = 0.0
		_wince_t = -1.0
	wince *= showing


func _apply() -> void:
	for entry in _meshes:
		var mesh: MeshInstance3D = entry[0]
		if is_instance_valid(mesh):
			mesh.set_blend_shape_value(entry[1], amount * (1.0 - spin_smear) * (1.0 - splay))
			if entry[2] >= 0:
				mesh.set_blend_shape_value(entry[2], scowl)
			if entry[3] >= 0:
				mesh.set_blend_shape_value(entry[3], cheery)
			if entry[4] >= 0:
				mesh.set_blend_shape_value(entry[4], annoyed)
			if entry[5] >= 0:
				mesh.set_blend_shape_value(entry[5], subjugated * (1.0 - spin_smear))
			if entry[6] >= 0:
				mesh.set_blend_shape_value(entry[6], spin_smear * (1.0 - subjugated))
			if entry[7] >= 0:
				mesh.set_blend_shape_value(entry[7], wince)
			if entry[8] >= 0:
				mesh.set_blend_shape_value(entry[8], splay * (1.0 - spin_smear))
			if entry[9] >= 0:
				mesh.set_blend_shape_value(entry[9], spin_smear * subjugated)
			if entry[10] >= 0:
				mesh.set_blend_shape_value(entry[10], amount * subjugated * (1.0 - spin_smear))
