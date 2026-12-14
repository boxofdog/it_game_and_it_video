class_name IdleFidgets
extends Node
## What the player character gets up to when you leave him alone (owner's
## list). A child of the CharacterMotor. Every so often he fidgets (scratches
## his head, sneezes, looks at his hand, wipes his hands, shifts his weight,
## crouches to stretch his legs); after a while he sits down on his bottom; and
## after a long wait he gets up, turns to the camera and waves, then waves
## harder, then waves both arms to get your attention. Moving cuts a fidget
## short; moving while he's sat down first plays him getting up.
##
## Moments the void head reacts to go out as the motor's `motion` signal:
## &"scratch_start" / &"scratch_end" and &"sneeze".

const FIDGETS := [&"fidget_scratch", &"fidget_sneeze", &"fidget_hand", &"fidget_wipe", &"fidget_sway", &"fidget_crouch"]
const WAVES := [&"wave", &"wave_big", &"wave_both"]
## Seconds into a clip at which to send a motion event.
const EVENTS := {
	&"fidget_scratch": [[0.4, &"scratch_start"], [1.47, &"scratch_end"]],
	&"fidget_sneeze": [[0.87, &"sneeze"]],
}

enum State { STANDING, SITTING_DOWN, SITTING, GETTING_UP, TURNING, WAVING }

## Seconds standing still before the first fidget, and between fidgets.
@export var first_fidget := 6.0
@export var fidget_gap_min := 7.0
@export var fidget_gap_max := 13.0
## Seconds of standing still before he sits down, and before he waves.
@export var sit_after := 45.0
@export var wave_after := 100.0
## Pause between the three waves.
@export var wave_gap := 1.2
## How fast he turns to face the camera (radians per second, eased).
@export var turn_rate := 5.0
## Standing up when you move is a bit quicker than when he gets up himself.
@export var hurried_get_up := 1.5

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
var _then_wave := false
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
	match state:
		State.SITTING_DOWN, State.SITTING:
			if wants_move:
				_get_up(visual, hurried_get_up, false)
			elif state == State.SITTING_DOWN and not visual.is_playing_action():
				_play(visual, &"sit_idle")
				state = State.SITTING
			elif state == State.SITTING:
				idle_time += delta
				if idle_time >= wave_after:
					_get_up(visual, 1.0, true)
			return
		State.GETTING_UP:
			if not visual.is_playing_action():
				_motor.held = false
				state = State.TURNING if _then_wave and not wants_move else State.STANDING
				if state == State.STANDING:
					_reset()
			return

	var busy := _motor.shaking or _motor.sliding or _motor.frozen or not _motor.is_on_floor() \
			or Vector2(_motor.velocity.x, _motor.velocity.z).length() > 0.1
	if wants_move or busy:
		if visual.is_playing_action():
			visual.stop_action()
		_reset()
		return
	idle_time += delta
	match state:
		State.STANDING:
			if visual.is_playing_action():
				return
			if idle_time >= sit_after and visual.play_action(&"sit_down"):
				_started(&"sit_down")
				state = State.SITTING_DOWN
				_motor.held = true  # sat down, he has to get up before going anywhere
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


func _get_up(visual: CharacterVisual, speed: float, then_wave: bool) -> void:
	_then_wave = then_wave
	_motor.held = true
	if visual.play_action(&"sit_up", speed):
		_started(&"sit_up")
		state = State.GETTING_UP
	else:
		_motor.held = false
		_reset()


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
	_then_wave = false
	if _motor:
		_motor.held = false
