class_name IdleFidgets
extends Node
## What the player character gets up to when you leave him alone (owner's
## list). A child of the CharacterMotor. On a steady rhythm he fidgets,
## slowly, since he's only waiting (scratches his head, sneezes, admires his
## nails, dusts himself off, twists about like a little kid), each one once
## in a shuffled order; then, on the same rhythm, he turns to the camera to
## get your attention: waves hopefully, cocks his head, waves harder, stares,
## fed up, waves both arms, frantic, and slumps; and last of all he flops onto
## his back and lies there until you move (Flop), if there's room to. Moving
## cuts any of it short and starts the rhythm over.
##
## Moments the void head reacts to go out as the motor's `motion` signal:
## &"scratch_start" / &"scratch_end", &"sneeze" and &"droop_start" /
## &"droop_end".

const FIDGETS := [&"fidget_scratch", &"fidget_sneeze", &"fidget_hand", &"fidget_dust", &"fidget_sway"]
## Trying to get your attention, in this order, each its own idle.
const WAVES := [&"wave", &"wave_hello", &"wave_big", &"wave_fed_up", &"wave_both"]
## Seconds into a clip at which to send a motion event (in step with the rig's
## clips in tools/blender/rig_character_template.py).
const EVENTS := {
	&"fidget_scratch": [[0.75, &"scratch_start"], [3.5, &"scratch_end"]],
	&"fidget_sneeze": [[1.73, &"sneeze"]],
	&"wave_both": [[4.4, &"droop_start"], [8.2, &"droop_end"]],
}
## Seconds into a clip at which his eyes screw shut, and for how long.
const EYES_SHUT := {
	&"fidget_sneeze": [1.6, 0.4],  # through the "choo"
}

enum State { STANDING, TURNING, DONE }

## Seconds standing still before the first fidget, and from the end of one
## fidget or wave to the start of the next.
@export var first_wait := 20.0
@export var gap := 20.0
## Fidgets before the first wave (each one once, then the waves, then nothing).
@export var fidgets_before_wave := 5
## Seconds idle after which he's annoyed to be got up off the ground.
@export var long_idle := 3600.0
## How fast he turns to face the camera (radians per second, eased).
@export var turn_rate := 5.0

var state := State.STANDING
var idle_time := 0.0

var _motor: CharacterMotor
var _next_at := 0.0
var _deck: Array[StringName] = []
var _fidgets_done := 0
var _clip := &""
var _clip_time := 0.0
var _sent := 0
var _waves_done := 0
var _flop: Flop
var _flop_yaw := 0.0


func _ready() -> void:
	_motor = get_parent() as CharacterMotor
	if _motor == null:
		push_warning("IdleFidgets must be a child of a CharacterMotor")
		return
	_flop = Flop.new()
	_flop.name = "Flop"
	add_child(_flop)
	_motor.visual_changed.connect(func(_v): _reset())
	_reset()


func _physics_process(delta: float) -> void:
	var visual := _motor.visual if _motor else null
	if visual == null:
		return
	_tick_events(delta)
	var wants_move := Vector2(_motor.move_direction.x, _motor.move_direction.z).length() > 0.1
	if _flop.phase != Flop.Phase.NONE:
		idle_time += delta
		if wants_move:
			_flop.get_up(idle_time >= long_idle)
		return
	var busy := _motor.shaking or _motor.sliding or _motor.frozen or not _motor.is_on_floor() \
			or Vector2(_motor.velocity.x, _motor.velocity.z).length() > 0.1
	if wants_move or busy or _motor.ledge_direction != Vector3.ZERO or _motor.get_water_depth() > 0.0:
		if visual.is_playing_action() and _clip != &"":
			visual.stop_action()  # only its own clips (not a get-up, say)
		_reset()
		return
	idle_time += delta
	match state:
		State.STANDING:
			if visual.is_playing_action():
				if _fidgets_done + _waves_done > 0:
					_next_at = idle_time + gap  # the gap counts from the end
				return
			if idle_time < _next_at:
				return
			if _waves_done >= WAVES.size():
				_flop_yaw = _flop.find_room(CharacterVisual.camera_facing_yaw(get_viewport().get_camera_3d()))
				state = State.DONE if is_nan(_flop_yaw) else State.TURNING
			elif _fidgets_done >= fidgets_before_wave:
				state = State.TURNING
			else:
				if _deck.is_empty():
					_deck.assign(FIDGETS)
					_deck.shuffle()
				_play(visual, _deck.pop_back())
				_fidgets_done += 1
				_next_at = idle_time + gap
		State.TURNING:
			var flopping := _waves_done >= WAVES.size()
			var target := _flop_yaw if flopping else CharacterVisual.camera_facing_yaw(get_viewport().get_camera_3d())
			var diff := angle_difference(_motor.facing_yaw, target)
			_motor.facing_yaw += diff * (1.0 - exp(-turn_rate * delta))
			if absf(diff) >= deg_to_rad(6.0):
				return
			if flopping:
				state = State.DONE
				play_now(&"flop")
			else:
				state = State.STANDING
				_play(visual, WAVES[_waves_done])
				_waves_done += 1
				_next_at = idle_time + gap


func _play(visual: CharacterVisual, clip: StringName) -> bool:
	if not visual.play_action(clip):
		return false
	_started(clip)
	return true


func _started(clip: StringName) -> void:
	_end_events()
	_clip = clip
	_clip_time = 0.0
	_sent = 0


func _tick_events(delta: float) -> void:
	if _clip == &"":
		return
	var visual := _motor.visual
	if visual == null or not visual.is_playing_action():
		_end_events()
		return
	var shut: Array = EYES_SHUT.get(_clip, [])
	if not shut.is_empty() and _clip_time < shut[0] and _clip_time + delta >= shut[0]:
		visual.close_eyes(shut[1])
	_clip_time += delta
	var events: Array = EVENTS.get(_clip, [])
	while _sent < events.size() and _clip_time >= events[_sent][0]:
		_motor.motion.emit(events[_sent][1])
		_sent += 1


## A clip ended or was cut short: finish anything it started (a scratch).
func _end_events() -> void:
	var events: Array = EVENTS.get(_clip, [])
	for i in range(_sent, events.size()):
		if String(events[i][1]).ends_with("_end"):
			_motor.motion.emit(events[i][1])
	_clip = &""
	_sent = 0


## Play an idle clip now (debug menu); moving still cuts it short.
## False if there's no such clip.
func play_now(clip: StringName) -> bool:
	if clip == &"flop":
		_end_events()
		return _flop.start()
	return _motor != null and _motor.visual != null and _play(_motor.visual, clip)


## Jump ahead to whatever he does next (debug menu).
func skip_ahead() -> void:
	if state == State.STANDING:
		_next_at = idle_time


## Seconds until the next fidget or the wave starts; -1 if none is pending.
func next_in() -> float:
	if state != State.STANDING or (_motor and _motor.visual and _motor.visual.is_playing_action()):
		return -1.0
	return maxf(_next_at - idle_time, 0.0)


## What's coming, for the debug readout.
func describe() -> String:
	if _flop.phase != Flop.Phase.NONE:
		return "flopped down, waiting for you to move"
	match state:
		State.TURNING: return "turning to you"
		State.DONE: return "done, waiting for you to move"
	var t := next_in()
	if t < 0.0:
		return "waving (%d/%d)" % [_waves_done, WAVES.size()] if _waves_done > 0 else "fidgeting (%d/%d)" % [_fidgets_done, fidgets_before_wave]
	var what := "flop" if _waves_done >= WAVES.size() \
			else "wave %d/%d" % [_waves_done + 1, WAVES.size()] if _fidgets_done >= fidgets_before_wave \
			else "fidget %d/%d" % [_fidgets_done + 1, fidgets_before_wave]
	return "%s in %.0f s" % [what, t]


func _reset() -> void:
	idle_time = 0.0
	state = State.STANDING
	_next_at = first_wait
	_fidgets_done = 0
	_waves_done = 0
	_deck.clear()
