class_name FollowThrough
extends SkeletonModifier3D
## Secondary motion on top of whatever animation is playing: the head and the
## arms follow the body on springs, so they lag behind its moves, overshoot and
## settle. They answer two things:
##  - the body turning (the character spinning, leaning, banking, and the
##    chest's own motion in the clip, scaled by `clip_weight`), and
##  - the body speeding up or slowing down along the ground (braking flops the
##    head forward and swings the arms ahead; setting off tips them back).
## Soft parts (the "belly" and "bum" jiggle bones, where the rig has them)
## ride springs too, by position: they slosh against the hips' every move,
## including the bounce of each step, and squash a little as they're pressed.
## GlbCharacterVisual adds one to its skeleton and sets the tuning each frame.

## Springs: how quickly each part catches up (Hz) and how much it wobbles
## (damping; lower overshoots more).
var head_hz := 2.6
var head_damping := 0.3
var arm_hz := 2.2
var arm_damping := 0.25
## How far braking/accelerating swings each part (radians per m/s² at rest).
var head_push := 0.02
var arm_push := 0.035
## The most each part can be thrown off (radians).
var head_max := 0.5
var arm_max := 0.7
## Soft parts: how quickly they catch up (Hz), how much they wobble, how far
## acceleration throws them (metres per m/s²), the most they move (metres)
## and how much they squash at full throw.
var soft_hz := 3.4
var soft_damping := 0.16
var soft_push := 0.0022
var soft_max := 0.03
var soft_squash := 0.22
## How much the chest's motion within the clip drives the springs (1 for
## transitions; less for looping cycles, which already have their own sway).
var clip_weight := 1.0
## Curling forward (radians): the chest takes `tuck_chest` of it, the head the
## rest on top, so he hunches over with his head forward and down.
var tuck := 0.0
var tuck_chest := 0.35

## Current throw of each part, as world rotation vectors (for tests and tuning).
var head_offset := Vector3.ZERO
var arm_offsets: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var soft_offsets: Array[Vector3] = []

var _chest := -1
var _head := -1
var _arms: Array[int] = []
var _hips := -1
var _soft: Array[int] = []
var _soft_vels: Array[Vector3] = []
var _prev_hips := Vector3.ZERO
var _prev_hips_vel := Vector3.ZERO
var _head_vel := Vector3.ZERO
var _arm_vels: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _prev_driver := Quaternion.IDENTITY
var _prev_pos := Vector3.ZERO
var _prev_vel := Vector3.ZERO
var _accel := Vector3.ZERO
var _primed := false


func _ready() -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	for i in skeleton.get_bone_count():
		match _key(skeleton.get_bone_name(i)):
			"chest": _chest = i
			"head": _head = i
			"upperarml", "upperarmr": _arms.append(i)
			"hips": _hips = i
			"belly", "bum":
				_soft.append(i)
				soft_offsets.append(Vector3.ZERO)
				_soft_vels.append(Vector3.ZERO)


static func _key(bone: String) -> String:
	var out := ""
	for c in bone.to_lower():
		if c >= "a" and c <= "z":
			out += c
	return out


## Fling the head and arms toward world direction `toward` (a jolt; they then
## swing back and wobble). `strength` is in radians per second.
func kick(toward: Vector3, strength: float) -> void:
	var d := Vector3(toward.x, 0, toward.z).normalized()
	_head_vel += Vector3.UP.cross(d) * strength
	for k in _arm_vels.size():
		_arm_vels[k] += Vector3.DOWN.cross(d) * strength * 1.5


## Forget all motion (after a teleport, say).
func reset() -> void:
	_primed = false
	head_offset = Vector3.ZERO
	_head_vel = Vector3.ZERO
	arm_offsets = [Vector3.ZERO, Vector3.ZERO]
	_arm_vels = [Vector3.ZERO, Vector3.ZERO]
	for k in _soft.size():
		soft_offsets[k] = Vector3.ZERO
		_soft_vels[k] = Vector3.ZERO


func _process_modification_with_delta(delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null or _chest < 0 or delta <= 0.0:
		return
	var world := skeleton.global_basis.orthonormalized().get_rotation_quaternion()
	var chest_rest := skeleton.get_bone_global_rest(_chest).basis.get_rotation_quaternion()
	var chest_now := skeleton.get_bone_global_pose(_chest).basis.orthonormalized().get_rotation_quaternion()
	var driver := world * chest_rest.slerp(chest_now, clip_weight)
	var pos := skeleton.global_position
	pos.y = 0.0  # along the ground only: steps and hops don't count
	var hips_pos := skeleton.global_transform * skeleton.get_bone_global_pose(_hips).origin if _hips >= 0 else skeleton.global_position
	if not _primed:
		_prev_hips = hips_pos
		_prev_hips_vel = Vector3.ZERO
		_prev_driver = driver
		_prev_pos = pos
		_prev_vel = Vector3.ZERO
		_accel = Vector3.ZERO
		_primed = true
	var vel := (pos - _prev_pos) / delta
	if vel.length() > 20.0:  # a teleport, not motion
		vel = _prev_vel
	_accel = _accel.lerp(((vel - _prev_vel) / delta).limit_length(40.0), 0.5)
	_prev_pos = pos
	_prev_vel = vel
	# How far the body turned this frame, as a world rotation vector.
	var turn := driver * _prev_driver.inverse()
	if turn.w < 0.0:
		turn = -turn
	var turned := turn.get_axis() * turn.get_angle() if turn.get_angle() > 1e-5 else Vector3.ZERO
	_prev_driver = driver

	var curl := world * Vector3.RIGHT * tuck  # about his own side axis: tipping forward
	if absf(tuck) > 1e-4:
		_apply(skeleton, _chest, curl * tuck_chest, world)
	if _head >= 0:
		var push := Vector3.UP.cross(-_accel) * head_push  # an upright weight tips against the acceleration
		var r := _spring(head_offset, _head_vel, push, turned, head_hz, head_damping, head_max, delta)
		head_offset = r[0]
		_head_vel = r[1]
		_apply(skeleton, _head, head_offset + curl * (1.0 - tuck_chest), world)
	for k in _arms.size():
		var push := Vector3.DOWN.cross(-_accel) * arm_push  # a hanging one swings against it too
		var r := _spring(arm_offsets[k], _arm_vels[k], push, turned, arm_hz, arm_damping, arm_max, delta)
		arm_offsets[k] = r[0]
		_arm_vels[k] = r[1]
		_apply(skeleton, _arms[k], arm_offsets[k], world)
	# Soft parts: the hips' own acceleration (bounces included) throws them.
	var hips_vel := (hips_pos - _prev_hips) / delta
	if hips_vel.length() > 20.0:
		hips_vel = _prev_hips_vel
	var hips_accel := ((hips_vel - _prev_hips_vel) / delta).limit_length(80.0)
	_prev_hips = hips_pos
	_prev_hips_vel = hips_vel
	for k in _soft.size():
		var w := TAU * soft_hz
		var sv := _soft_vels[k] + (w * w * (-hips_accel * soft_push - soft_offsets[k]) - 2.0 * soft_damping * w * _soft_vels[k]) * delta
		var off := soft_offsets[k] + sv * delta
		if off.length() > soft_max:
			off = off.limit_length(soft_max)
			sv *= 0.5
		soft_offsets[k] = off
		_soft_vels[k] = sv
		_apply_soft(skeleton, _soft[k], off)


## One step of a part's spring. `push` is where acceleration throws it (the
## spring's resting offset); `turned` is the body's turn this frame, which the
## part lags behind.
static func _spring(offset: Vector3, vel: Vector3, push: Vector3, turned: Vector3, hz: float, damping: float, limit: float, dt: float) -> Array:
	var w := TAU * hz
	vel += (w * w * (push - offset) - 2.0 * damping * w * vel) * dt
	offset += vel * dt - turned
	if offset.length() > limit:
		offset = offset.limit_length(limit)
		vel *= 0.5
	return [offset, vel]


## Shift a soft bone by `offset` (world metres) on top of its animated pose,
## squashing it (keeping its volume) as it's pushed down, stretching up.
func _apply_soft(skeleton: Skeleton3D, bone: int, offset: Vector3) -> void:
	var parent := skeleton.get_bone_parent(bone)
	var parent_basis := skeleton.global_basis * (skeleton.get_bone_global_pose(parent).basis if parent >= 0 else Basis())
	skeleton.set_bone_pose_position(bone, skeleton.get_bone_pose_position(bone) + parent_basis.inverse() * offset)
	var k := 1.0 + clampf(offset.y / soft_max, -1.0, 1.0) * soft_squash
	skeleton.set_bone_pose_scale(bone, skeleton.get_bone_pose_scale(bone) * Vector3(1.0 / sqrt(k), k, 1.0 / sqrt(k)))


## Turn a bone by `offset` (a world rotation vector) on top of its animated pose.
static func _apply(skeleton: Skeleton3D, bone: int, offset: Vector3, world: Quaternion) -> void:
	if offset.length() < 1e-5:
		return
	var parent := skeleton.get_bone_parent(bone)
	var parent_rot := skeleton.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion() if parent >= 0 else Quaternion.IDENTITY
	var global_rot := skeleton.get_bone_global_pose(bone).basis.orthonormalized().get_rotation_quaternion()
	var thrown := world.inverse() * Quaternion(offset.normalized(), offset.length()) * world * global_rot
	skeleton.set_bone_pose_rotation(bone, (parent_rot.inverse() * thrown).normalized())
