class_name IdleFidgets
extends Node
## What the player character gets up to when you leave him alone (owner's
## list). A child of the CharacterMotor. Every so often he fidgets, slowly,
## since he's only waiting (scratches his head, sneezes, admires his nails,
## dusts himself off, twists about like a little kid); after a long wait he
## turns to the camera and waves, then waves harder, then waves both arms to
## get your attention. Moving cuts any of it short.
##
## Moments the void head reacts to go out as the motor's `motion` signal:
## &"scratch_start" / &"scratch_end" and &"sneeze".

const FIDGETS := [&"fidget_scratch", &"fidget_sneeze", &"fidget_hand", &"fidget_dust", &"fidget_sway"]
const WAVES := [&"wave", &"wave_big", &"wave_both"]
## Seconds into a clip at which to send a motion event (in step with the rig's
## clips in tools/blender/rig_character_template.py).
const EVENTS := {
	&"fidget_scratch": [[0.75, &"scratch_start"], [3.5, &"scratch_end"]],
	&"fidget_sneeze": [[1.73, &"sneeze"]],
}
## Seconds into a clip at which his eyes screw shut, and for how long.
const EYES_SHUT := {
	&"fidget_sneeze": [1.6, 0.4],  # through the "choo"
}

enum State { STANDING, TURNING, WAVING }

## Seconds standing still before the first fidget, and between fidgets.
@export var first_fidget := 6.0
@export var fidget_gap_min := 7.0
@export var fidget_gap_max := 13.0
## Seconds of standing still before he waves at the camera.
@export var wave_after := 100.0
## Pause between the three waves.
@export var wave_gap := 1.2
## How fast he turns to face the camera (radians per second, eased).
@export var turn_rate := 5.0

var state := State.STANDING
var idle_time := 0.0

var _motor: CharacterMotor
var _next_fidget := 0.0
var _last_fidget := &""
var _clip := &""
var _clip_time := 0.0
var _sent := 0
var _wave := 0
var _wave_wait := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_motor = get_parent() as CharacterMotor
	if _motor == null:
		push_warning("IdleFidgets must be a child of a CharacterMotor")
		return
	_motor.visual_changed.connect(func(_v): _reset())
	_reset()


func _physics_process(delta: float) -> void:
	var visual := _motor.visual if _motor else null
	if visual == null:
		return
	_tick_events(delta)
	var wants_move := Vector2(_motor.move_direction.x, _motor.move_direction.z).length() > 0.1
	var busy := _motor.shaking or _motor.sliding or _motor.frozen or not _motor.is_on_floor() \
			or Vector2(_motor.velocity.x, _motor.velocity.z).length() > 0.1
	if wants_move or busy or _motor.ledge_direction != Vector3.ZERO or _motor.get_water_depth() > 0.0:
		if visual.is_playing_action():
			visual.stop_action()
		_reset()
		return
	idle_time += delta
	match state:
		State.STANDING:
			if visual.is_playing_action():
				return
			if idle_time >= wave_after:
				state = State.TURNING
			elif idle_time >= _next_fidget:
				var pick: StringName = FIDGETS[_rng.randi() % FIDGETS.size()]
				if pick == _last_fidget:
					pick = FIDGETS[(FIDGETS.find(pick) + 1) % FIDGETS.size()]
				_play(visual, pick)
				_last_fidget = pick
				_next_fidget = idle_time + _rng.randf_range(fidget_gap_min, fidget_gap_max)
		State.TURNING:
			var cam := get_viewport().get_camera_3d()
			var toward := cam.global_basis.z if cam else Vector3.BACK
			var target := atan2(-toward.x, -toward.z)
			var diff := angle_difference(_motor.facing_yaw, target)
			_motor.facing_yaw += diff * (1.0 - exp(-turn_rate * delta))
			if absf(diff) < deg_to_rad(6.0):
				state = State.WAVING
				_wave = 0
				_wave_wait = 0.0
		State.WAVING:
			if visual.is_playing_action():
				return
			_wave_wait -= delta
			if _wave_wait > 0.0:
				return
			if _wave >= WAVES.size():
				_reset()  # nobody came; back to pottering about
				return
			_play(visual, WAVES[_wave])
			_wave += 1
			_wave_wait = wave_gap


func _play(visual: CharacterVisual, clip: StringName) -> void:
	if visual.play_action(clip):
		_started(clip)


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


func _reset() -> void:
	idle_time = 0.0
	state = State.STANDING
	_next_fidget = first_fidget
