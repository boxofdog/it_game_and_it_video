class_name Flop
extends Node
## The last of the Imp's idles (IdleFidgets, whose child it is): nobody came,
## so he throws his arms out like a starfish, flops onto his back and lies there
## looking up, breathing and blinking, until he's steered. Then he rolls over
## and picks himself up just as he does after a tumble (Ragdoll.rise_from).
## Kept waiting far too long (`annoyed`), he first looks over at the camera,
## annoyed, and takes his time getting up.
##
## He's `frozen` all the while, so whatever checks that leaves him be, and the
## motor's `lying` is on, for whatever cares where his body is.

const CLIPS := [&"flop", &"flop_lie"]

enum Phase { NONE, FALLING, LYING, GLARING, RISING }

## Seconds into the `flop` clip at which he's past saving (in step with
## FLOP_TOPPLE in tools/blender/rig_character_template.py). Steered before
## that, he just carries on.
const TOPPLE := 40.0 / 30.0

## Seconds he looks at the camera before getting up annoyed, and how fast he
## then gets up (1 = as after a tumble).
@export var glare_time := 1.6
@export var annoyed_speed := 0.6
## How far off facing the camera he does it (degrees, either side), so he's
## seen lying at a slant and not feet first.
@export var slant := 35.0
## The clear, level ground he needs behind him, and to either side (metres).
@export var room_behind := 1.1
@export var room_beside := 0.4
## How much the ground there may rise or fall (metres).
@export var level_within := 0.06

var phase := Phase.NONE

var _motor: CharacterMotor
var _asked := false  # steered since he started falling
var _annoyed := false
var _glared := 0.0
var _held := {}  # the pose he gets up from (see Ragdoll.rise_from)


func _ready() -> void:
	_motor = get_parent().get_parent() as CharacterMotor


## The way to face to flop with room to lie, `slant` off `camera_yaw` or
## failing that any other way (radians), or NAN if he's hemmed in or on a slope.
func find_room(camera_yaw: float) -> float:
	for turn: float in [slant, -slant, 0.0, 80.0, -80.0, 125.0, -125.0, 180.0]:
		if _has_room(camera_yaw + deg_to_rad(turn)):
			return camera_yaw + deg_to_rad(turn)
	return NAN


func _has_room(facing: float) -> bool:
	var back := Basis(Vector3.UP, facing) * Vector3.BACK
	var side := back.cross(Vector3.UP)
	var at := _motor.global_position
	for beside: float in [-room_beside, 0.0, room_beside]:
		var from := at + side * beside
		if _hit(from + Vector3.UP * 0.3, from + back * room_behind + Vector3.UP * 0.3):
			return false
		for behind: float in [0.0, 0.5, 1.0]:
			var over := from + back * room_behind * behind
			var ground := _hit(over + Vector3.UP * 0.5, over + Vector3.DOWN * 0.5)
			if not ground or absf(ground.position.y - at.y) > level_within:
				return false
	return true


func _hit(from: Vector3, to: Vector3) -> Dictionary:
	return _motor.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1, [_motor.get_rid()]))


## Throw himself down where he stands. False if he can't.
func start() -> bool:
	if phase != Phase.NONE or _motor.frozen or not _motor.visual.play_action(&"flop", 1.0, -1.0, &"flop_lie"):
		return false
	phase = Phase.FALLING
	_asked = false
	_annoyed = false
	_motor.frozen = true
	_motor.lying = true
	_motor.visual.set_head_look()
	return true


## Steered: up he gets, once he's landed.
func get_up(annoyed := false) -> void:
	if phase == Phase.FALLING and _motor.visual.animation_player.current_animation_position < TOPPLE:
		_end()
	elif phase != Phase.NONE and not _asked:
		_asked = true
		_annoyed = annoyed


func _physics_process(delta: float) -> void:
	if phase == Phase.NONE:
		return
	var v := _motor.visual
	if not _motor.frozen or _motor.ragdoll.limp or not v.current in CLIPS:
		_end()  # something else has hold of him now
		return
	match phase:
		Phase.FALLING:
			if v.current == &"flop_lie":
				phase = Phase.LYING
		Phase.LYING:
			if _asked and _annoyed:
				phase = Phase.GLARING
				_glared = 0.0
				v.pull_face(&"annoyed", glare_time + v.clip_length(&"get_up_prone") / annoyed_speed)
			elif _asked:
				_hold_pose()
		Phase.GLARING:
			_look_at_camera()
			_glared += delta
			if _glared >= glare_time:
				_hold_pose()
		Phase.RISING:
			if not _held.is_empty():
				_rise()


## Turn his head to the camera, wherever it is, from how the clip holds it.
func _look_at_camera() -> void:
	var sk := _motor.visual.get_skeleton()
	var head := sk.find_bone("head")
	var frame := sk.global_basis * sk.get_bone_global_pose(head).basis * sk.get_bone_global_rest(head).basis.inverse()
	var to := frame.orthonormalized().inverse() * get_viewport().get_camera_3d().global_basis.z
	_motor.visual.set_head_look(rad_to_deg(atan2(-to.y, Vector2(to.x, to.z).length())), rad_to_deg(atan2(to.x, to.z)))


## Take the pose he's drawn in, which can only be read as the skeleton updates.
func _hold_pose() -> void:
	phase = Phase.RISING
	_held = {}
	var sk := _motor.visual.get_skeleton()
	sk.skeleton_updated.connect(func() -> void:
		for i in sk.get_bone_count():  # all of them: lying flat slides his head forward on his neck
			_held[i] = sk.global_transform * sk.get_bone_global_pose(i), CONNECT_ONE_SHOT)


## Hand over to the ragdoll's get-up. On a physics tick, as it moves him to
## where his body lies: any later in the frame and he's drawn there once in
## the old pose.
func _rise() -> void:
	var sk := _motor.visual.get_skeleton()
	var along: Vector3 = _held[sk.find_bone("head")].origin - _held[sk.find_bone("hips")].origin
	phase = Phase.NONE
	_motor.lying = false
	_motor.visual.set_head_look()
	_motor.ragdoll.rise_from(_held, along, false, annoyed_speed if _annoyed else 1.0)


## Leave it there: he carries on with whatever comes next.
func _end() -> void:
	phase = Phase.NONE
	if _motor.visual.current in CLIPS:
		_motor.visual.stop_action()
	_motor.lying = false
	if not _motor.ragdoll.limp:
		_motor.frozen = false
