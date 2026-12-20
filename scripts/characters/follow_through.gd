class_name FollowThrough
extends SkeletonModifier3D
## Secondary motion on top of whatever animation is playing: the head and the
## arms follow the body on springs, so they lag behind its moves, overshoot and
## settle. They answer two things:
##  - the body turning (the character spinning, leaning, banking, and the
##    chest's own motion in the clip, scaled by `clip_weight`), and
##  - the body speeding up or slowing down along the ground (braking flops the
##    head forward and swings the arms ahead; setting off tips them back).
## The arms are noodles: past the shoulder, each joint down the forearm chain
## (forearm, forearm_mid, forearm_end, hand) rides its own spring, lagging the
## segment above it, so a swing ripples down the arm and the fist flops last
## and overshoots. They only bend (no twist round the arm, which pinches the
## mesh) and each joint is capped, so the curve stays spread along the arm.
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
## Noodle joints: how quickly each catches up (Hz), how much it wobbles, how
## much of the segment above's turn it lags (0 rigid .. 1 full inertia), the
## most each joint bends (radians) and how far acceleration swings it.
var noodle_hz := 5.0
var noodle_damping := 0.18
var noodle_lag := 0.35
var noodle_max := deg_to_rad(20.0)
var noodle_push := 0.02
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
## Arms flung out to the sides (radians), like a kid spinning round: each
## upper arm swings away from the chest about its shoulder, whatever the clip
## has it doing, and the noodle forearms trail after it.
var arms_out := 0.0
## Less than that for each arm (radians), for a drift down and back up.
var arm_droop := PackedFloat32Array()
## How much the arms lag the body's turning (1 = fully). Held out stiff while
## spinning they trail only a little, or they'd swing in round his body.
var arm_turn_share := 1.0
## Reaching out with his powers toward `reach_target` (a world point), `reach`
## of the way (0..1): each upper arm swings on its shoulder to point at it,
## aimed `reach_spread` metres to its own side so his hands frame it rather
## than cross, and raised `reach_raise` radians above it (held up toward it,
## levitating it, so the pose reads from above rather than pointing at the
## camera), and the forearm chain straightens along it by `reach_straight`
## (the noodles still wobble on top). `tremble` (radians) shakes each arm
## with the strain at about `tremble_hz`, each out of step with the other.
var reach := 0.0
var reach_target := Vector3.ZERO
var reach_spread := 0.55
var reach_raise := deg_to_rad(30.0)
var reach_straight := 0.8
var tremble := 0.0
var tremble_hz := 11.0
## One arm only (0..1): the lead arm (the right, unless the target is off to
## his left) reaches straight at the target and the other swings back.
var reach_one := 0.0
## Which way the lead arm is (a world direction): the arm on that side of
## the body leads, whichever side the target's on. Zero picks it as above.
var reach_lead := Vector3.ZERO
## Lunging into a one-armed reach (0..1): the chest twists the lead shoulder
## toward the target, leans toward it and tips to the lead side, by
## `lunge_angles` (twist, lean, tilt; radians).
var lunge := 0.0
var lunge_angles := Vector3(deg_to_rad(30.0), deg_to_rad(14.0), deg_to_rad(9.0))
## Clapping (0..1 of the pose): both upper arms held out in front, splayed
## `clap_splay` out and `clap_dip` down (per unit forward), opening wider by
## `clap_wide`; the forearms fold in across the front by `clap_fold` to
## smack the fists together when `clap_open` is 0, swinging out to point
## ahead at 1. The head nods forward `clap_nod` radians on top. The visual
## drives the rhythm.
var clap := 0.0
var clap_open := 1.0
var clap_nod := 0.0
var clap_splay := 0.3
var clap_dip := 0.15
var clap_wide := 0.35
var clap_fold := 1.7
## The head thrown back on its gimbal (radians), trembling `head_tremble`
## radians at about `head_tremble_hz` on top.
var head_throw := 0.0
var head_tremble := 0.0
var head_tremble_hz := 9.0
var _tremble_time := 0.0
## The rebound after letting go of something he held with his powers: a
## spring (`rebound_hz`, `rebound_damping`) set going by `recoil()`. While the
## reach is still letting go it raises the held arms (they fly up), and as the
## reach fades the free arms swing by it about his shoulders (+ forward/up),
## so they fling up, drop, swing back past their hang and wobble to rest, the
## noodle forearms whipping after them.
var rebound := 0.0
var rebound_hz := 2.0
var rebound_damping := 0.3
var _rebound_vel := 0.0
## Curling forward (radians) down the spine, more at the top, the way a back
## hunches: shares for the lower back, midsection and chest. On a rig with only
## a chest it all goes there.
var tuck := 0.0
const TUCK_SHARES := {"lowerback": 0.2, "midsection": 0.35, "chest": 0.45}
## Goo (0..1): a floppy spine (a subjugated villager). Each spine bone bends on
## a loose spring (`goo_hz`, `goo_damping`), thrown by the hips' acceleration
## along the ground (`goo_push`) and bobbing with each step (`goo_bounce`), and
## follows the bend below it (`goo_lag`), so a sway ripples up the back. Even
## standing still it wanders, swaying `goo_wander` radians at about
## `goo_wander_hz`. It only bends, never twists, and at most `goo_max` radians a
## joint, so the body never folds. Twitches (Twitch) land underneath it.
var goo := 0.0
var goo_hz := 1.05
var goo_damping := 0.12
var goo_push := 0.04
var goo_bounce := 0.035
var goo_lag := 0.6
var goo_wander := deg_to_rad(8.0)
var goo_wander_hz := 0.35
var goo_max := deg_to_rad(19.0)
var goo_offsets: Array[Vector3] = []
var _goo_vels: Array[Vector3] = []
var _goo_time := 0.0
## Where he's looking, relative to how the clip holds his head, as (pitch,
## yaw, roll) in radians: + pitch looks down, + yaw to his left, + roll tips
## his head to his left. The eyes (an "eyes" bone at the ball's centre, where
## the rig has one) dart there first, quick and within `eye_min`..`eye_max`;
## the head turns `head_share` of the way on its gimbal, slower, and the eyes
## make up the rest, so they settle back toward centre as it arrives. The head
## is clamped to `look_min`..`look_max` and sprung (`look_hz`, `look_damping`),
## turning about a point `look_pivot` metres up the head bone, inside the ball
## like a skull on the top of the spine: looking down nods rather than the
## whole ball toppling. `nod` (radians) pitches the head down on top, and the
## eyes go along with it (a tuck, not a stare).
var look := Vector3.ZERO
var nod := 0.0
var head_share := 0.55
## A point in the world (global) the eyes stay on, or null to just follow
## `look`. With one, the eyes aim each frame from where the head actually is
## (its clip, wobble, nod and turn included), so they stay locked on it the
## way real eyes do. The point glides (`target_glide` per second) rather than
## jumping when, say, the cursor slips off a roof onto the ground behind.
var look_target = null
var target_glide := 10.0
var eye_min := Vector2(deg_to_rad(-25.0), deg_to_rad(-35.0))
var eye_max := Vector2(deg_to_rad(25.0), deg_to_rad(35.0))
## The eyes ease after their aim (smooth pursuit, not a snap), never faster
## than `eye_max_speed` (radians a second), so even a big swing glides.
var eye_hz := 4.5
var eye_damping := 1.0
var eye_max_speed := deg_to_rad(240.0)
## The eyes' angles right now (pitch, yaw), and how far (radians) they're off
## the target after this frame (for tests and tuning).
var eyes_now := Vector2.ZERO
var eye_aim_error := 0.0
var _eyes_vel := Vector2.ZERO
var _eyes := -1
var _target := Vector3.ZERO
var _has_target := false
var look_min := Vector3(deg_to_rad(-30.0), deg_to_rad(-65.0), deg_to_rad(-25.0))
var look_max := Vector3(deg_to_rad(40.0), deg_to_rad(65.0), deg_to_rad(25.0))
var look_hz := 3.0
var look_damping := 0.8
var look_pivot := 0.09
## The gimbal's actual angles right now (after clamping and the spring).
var look_now := Vector3.ZERO
var _look_vel := Vector3.ZERO

## Current throw of each part, as world rotation vectors (for tests and tuning).
var head_offset := Vector3.ZERO
var arm_offsets: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var soft_offsets: Array[Vector3] = []
## Each arm's noodle joints' current bends (world rotation vectors), per side.
var noodle_offsets: Array = []

var _chest := -1
## Spine bones with their share of a tuck (just the chest on a simple rig).
var _spine: Dictionary = {}
var _head := -1
var _arms: Array[int] = []
var _hips := -1
var _soft: Array[int] = []
var _soft_vels: Array[Vector3] = []
var _prev_hips := Vector3.ZERO
var _prev_hips_vel := Vector3.ZERO
var _head_vel := Vector3.ZERO
var _arm_vels: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
## Per side: bone ids down the forearm chain, their parents, velocities and the
## world rotation each one's parent had last frame.
var _noodles: Array = []
var _noodle_parents: Array = []
var _noodle_vels: Array = []
var _noodle_prev: Array = []
var _noodle_primed := false
var _right_arm := -1
var _prev_world := Quaternion.IDENTITY
var _prev_chest := Quaternion.IDENTITY
var _prev_pos := Vector3.ZERO
var _prev_vel := Vector3.ZERO
var _accel := Vector3.ZERO
var _primed := false
var _s_off := Vector3.ZERO
var _s_vel := Vector3.ZERO


func _ready() -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	for i in skeleton.get_bone_count():
		var k := _key(skeleton.get_bone_name(i))
		match k:
			"eyes": _eyes = i
			"chest":
				_chest = i
				_spine[i] = TUCK_SHARES["chest"]
			"lowerback", "midsection":
				_spine[i] = TUCK_SHARES[k]
			"head": _head = i
			"upperarml": _arms.append(i)
			"upperarmr":
				_arms.append(i)
				_right_arm = i
			"hips": _hips = i
			"belly", "bum":
				_soft.append(i)
				soft_offsets.append(Vector3.ZERO)
				_soft_vels.append(Vector3.ZERO)
	if _spine.size() == 1:
		_spine[_chest] = 1.0
	for bone in _spine:
		goo_offsets.append(Vector3.ZERO)
		_goo_vels.append(Vector3.ZERO)
	for arm in _arms:
		var side := skeleton.get_bone_name(arm).right(1)
		var chain: Array[int] = []
		var parents: Array[int] = []
		for name in ["forearm", "forearm_mid", "forearm_end", "hand"]:
			var b := skeleton.find_bone("%s.%s" % [name, side])
			if b >= 0:
				chain.append(b)
				parents.append(skeleton.get_bone_parent(b))
		_noodles.append(chain)
		_noodle_parents.append(parents)
		noodle_offsets.append(chain.map(func(_b): return Vector3.ZERO))
		_noodle_vels.append(chain.map(func(_b): return Vector3.ZERO))
		_noodle_prev.append(chain.map(func(_b): return Quaternion.IDENTITY))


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


## Flick one arm (0 or 1) with world spin `spin` (radians a second, a
## rotation vector): it swings off and flops back on its spring (a twitch).
func flick(side: int, spin: Vector3) -> void:
	if side >= 0 and side < _arm_vels.size():
		_arm_vels[side] += spin
	if side >= 0 and side < _noodle_vels.size() and not _noodle_vels[side].is_empty():
		_noodle_vels[side][0] += spin * 0.6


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
	for k in goo_offsets.size():
		goo_offsets[k] = Vector3.ZERO
		_goo_vels[k] = Vector3.ZERO
	for side in _noodles.size():
		for j in _noodles[side].size():
			noodle_offsets[side][j] = Vector3.ZERO
			_noodle_vels[side][j] = Vector3.ZERO
	_noodle_primed = false
	rebound = 0.0
	_rebound_vel = 0.0
	look_now = Vector3.ZERO
	_look_vel = Vector3.ZERO
	eyes_now = Vector2.ZERO
	_eyes_vel = Vector2.ZERO
	_has_target = false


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
		_prev_world = world
		_prev_chest = chest_now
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
	# Compare both poses at the same weight. Dropping the seated chest's
	# influence on get-up would otherwise kick the head and arms in one frame.
	var previous := _prev_world * chest_rest.slerp(_prev_chest, clip_weight)
	var turn := driver * previous.inverse()
	if turn.w < 0.0:
		turn = -turn
	var turn_angle := turn.get_angle()
	var turned := turn.get_axis() * turn_angle if turn_angle > 1e-5 else Vector3.ZERO
	_prev_world = world
	_prev_chest = chest_now

	var hips_vel := (hips_pos - _prev_hips) / delta
	if hips_vel.length() > 20.0:
		hips_vel = _prev_hips_vel
	var hips_accel := ((hips_vel - _prev_hips_vel) / delta).limit_length(80.0)
	_prev_hips = hips_pos
	_prev_hips_vel = hips_vel

	var curl := world * Vector3.RIGHT * tuck  # about his own side axis: tipping forward
	if absf(tuck) > 1e-4:
		for bone in _spine:  # from the hips up, so each rides the one below
			_apply(skeleton, bone, curl * _spine[bone], world)
	if goo > 1e-3:
		_apply_goo(skeleton, world, hips_accel, delta)
	if lunge > 1e-3 and reach > 1e-3:
		_apply_lunge(skeleton, world)
	if _head >= 0:
		var push := Vector3.UP.cross(-_accel) * head_push  # an upright weight tips against the acceleration
		_step_spring(head_offset, _head_vel, push, turned, head_hz, head_damping, head_max, delta)
		head_offset = _s_off
		_head_vel = _s_vel
		_apply(skeleton, _head, head_offset, world)
		_apply_look(skeleton, world, delta)
		_apply_throw(skeleton)
	if arms_out > 1e-3:
		var chest_at := skeleton.global_transform * skeleton.get_bone_global_pose(_chest).origin
		for k in _arms.size():
			var arm: int = _arms[k]
			var out := skeleton.global_transform * skeleton.get_bone_global_pose(arm).origin - chest_at
			out.y = 0.0
			var lift := maxf(arms_out - (arm_droop[k] if k < arm_droop.size() else 0.0), 0.0)
			if out.length() > 1e-4:
				_apply(skeleton, arm, Vector3.DOWN.cross(out.normalized()).normalized() * lift, world)
	var arm_push_vec := Vector3.DOWN.cross(-_accel) * arm_push * _fling_share()
	var arm_turned := turned * arm_turn_share
	for k in _arms.size():
		# A hanging one swings against it too (held out stiff while spinning,
		# much less: running round in a tight circle would fling one arm up
		# and the other into his side).
		_step_spring(arm_offsets[k], _arm_vels[k], arm_push_vec, arm_turned, arm_hz, arm_damping, arm_max, delta)
		arm_offsets[k] = _s_off
		_arm_vels[k] = _s_vel
		_apply(skeleton, _arms[k], arm_offsets[k], world)
	_update_rebound(delta)
	if reach > 1e-3:
		_apply_reach(skeleton, world, delta)
	if clap > 1e-3:
		_apply_clap(skeleton, world)
	_swing_rebound(skeleton, world)
	_update_noodles(skeleton, world, delta)
	# Soft parts: the hips' own acceleration (bounces included) throws them.
	var sw := TAU * soft_hz
	for k in _soft.size():
		var sv := _soft_vels[k] + (sw * sw * (-hips_accel * soft_push - soft_offsets[k]) - 2.0 * soft_damping * sw * _soft_vels[k]) * delta
		var off := soft_offsets[k] + sv * delta
		if off.length() > soft_max:
			off = off.limit_length(soft_max)
			sv *= 0.5
		soft_offsets[k] = off
		_soft_vels[k] = sv
		_apply_soft(skeleton, _soft[k], off)


## Down each arm, every joint lags the segment above it (which has just been
## posed, wobble and all), so the swing travels down to the fist.
func _update_noodles(skeleton: Skeleton3D, world: Quaternion, delta: float) -> void:
	var push := Vector3.DOWN.cross(-_accel) * noodle_push * _fling_share()  # (as the arms)
	for side in _noodles.size():
		var chain: Array = _noodles[side]
		var parents: Array = _noodle_parents[side]
		for j in chain.size():
			var bone: int = chain[j]
			var parent: int = parents[j]
			var parent_rot := world * skeleton.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
			if not _noodle_primed:
				_noodle_prev[side][j] = parent_rot
			var dq: Quaternion = parent_rot * _noodle_prev[side][j].inverse()
			_noodle_prev[side][j] = parent_rot
			if dq.w < 0.0:
				dq = -dq
			var dq_angle := dq.get_angle()
			var turned := dq.get_axis() * dq_angle * noodle_lag if dq_angle > 1e-5 else Vector3.ZERO
			_step_spring(noodle_offsets[side][j], _noodle_vels[side][j], push, turned, noodle_hz, noodle_damping, noodle_max, delta)
			# Bend only: drop any twist about the segment itself.
			var along := (world * skeleton.get_bone_global_pose(bone).basis.orthonormalized().get_rotation_quaternion() * Vector3.UP).normalized()
			var off := _s_off - along * _s_off.dot(along)
			noodle_offsets[side][j] = off
			_noodle_vels[side][j] = _s_vel - along * _s_vel.dot(along)
			_apply(skeleton, bone, off, world)
	_noodle_primed = true


## Kick the arms up (`speed` radians a second): the release's rebound.
func recoil(speed: float) -> void:
	_rebound_vel += speed


func _update_rebound(delta: float) -> void:
	if absf(rebound) < 1e-4 and absf(_rebound_vel) < 1e-3:
		rebound = 0.0
		_rebound_vel = 0.0
		return
	var w := TAU * rebound_hz
	_rebound_vel += (-w * w * rebound - 2.0 * rebound_damping * w * _rebound_vel) * delta
	rebound += _rebound_vel * delta


## The free arms' share of the rebound (what the reach no longer holds).
func _swing_rebound(skeleton: Skeleton3D, world: Quaternion) -> void:
	if rebound == 0.0 or reach >= 1.0:
		return
	# About his own left (the skeleton's X): turning against it lifts an arm
	# held forward up, a hanging one forward.
	var lift := world * Vector3.RIGHT * -rebound * (1.0 - reach)
	for arm in _arms:
		_apply(skeleton, arm, lift, world)


## The floppy spine (see `goo`), from the hips up so each bone rides the one below.
func _apply_goo(skeleton: Skeleton3D, world: Quaternion, hips_accel: Vector3, delta: float) -> void:
	_goo_time += delta
	var side := world * Vector3.RIGHT  # pitching about it tips forward and back
	var front := world * Vector3.BACK  # rolling about it tips side to side
	var t := _goo_time * TAU * goo_wander_hz
	var flat := Vector3(_accel.x, 0.0, _accel.z)
	var base_push := Vector3.UP.cross(-flat) * goo_push + side * hips_accel.y * goo_bounce
	var k := 0
	var below := Vector3.ZERO
	for bone in _spine:
		var push := base_push + (side * sin(t * 0.73 + 1.3 + k * 1.1) + front * sin(t + k * 0.9)) * goo_wander + below * goo_lag
		_step_spring(goo_offsets[k], _goo_vels[k], push, Vector3.ZERO, goo_hz, goo_damping, goo_max, delta)
		var bend := _s_off
		bend.y = 0.0  # bend only, never twist
		goo_offsets[k] = bend
		_goo_vels[k] = _s_vel
		_apply(skeleton, bone, bend * goo, world)
		below = bend
		k += 1


## Arms out toward `reach_target`, straining (see `reach`), or one arm
## (`reach_one`) with the other swung back.
func _apply_reach(skeleton: Skeleton3D, world: Quaternion, delta: float) -> void:
	_tremble_time += delta
	var chest_at := skeleton.global_transform * skeleton.get_bone_global_pose(_chest).origin
	var toward := reach_target - chest_at
	var across := Vector3.UP.cross(Vector3(toward.x, 0.0, toward.z)).normalized()
	var lead := _lead_side(skeleton, chest_at, across)
	for k in _arms.size():
		var arm: int = _arms[k]
		var shoulder := skeleton.global_transform * skeleton.get_bone_global_pose(arm).origin
		var side := signf((shoulder - chest_at).dot(across))
		var leading := side == lead
		var weight := reach * (1.0 if leading else 1.0 - reach_one)
		var spread := reach_spread * (1.0 - reach_one)
		var aim := (reach_target + across * side * spread - shoulder).normalized()
		var level := Vector3(aim.x, 0.0, aim.z).normalized()
		var rise := minf(asin(clampf(aim.y, -1.0, 1.0)) + reach_raise + maxf(rebound, 0.0), deg_to_rad(80.0))
		aim = level * cos(rise) + Vector3.UP * sin(rise)
		if not leading and reach_one > 0.0:
			# The free arm swings back and down, balancing the shove.
			var back := (Vector3.DOWN * 1.4 - level).normalized()
			_align(skeleton, arm, back, reach * reach_one * 0.7, world)
		if weight <= 1e-3:
			continue
		_align(skeleton, arm, aim, weight, world)
		if tremble > 0.0:
			var t := _tremble_time * TAU * tremble_hz
			var shake := Vector3(sin(t + k * 1.9), sin(t * 1.37 + 0.6 + k * 0.8), sin(t * 0.83 + 2.1 + k * 2.6))
			shake -= aim * shake.dot(aim)  # bend, never twist
			_apply(skeleton, arm, shake * tremble * weight, world)
		if k < _noodles.size():
			for bone: int in _noodles[k]:
				_align(skeleton, bone, aim, weight * reach_straight, world)


## Clapping (see `clap`): each upper arm points ahead of its shoulder, angled
## in toward the clap, and the forearm chain on into the middle, so the
## fists meet there when `clap_open` is 0.
func _apply_clap(skeleton: Skeleton3D, world: Quaternion) -> void:
	if _arms.size() < 2:
		return
	var xf := skeleton.global_transform
	var p0 := xf * skeleton.get_bone_global_pose(_arms[0]).origin
	var p1 := xf * skeleton.get_bone_global_pose(_arms[1]).origin
	var mid := (p0 + p1) * 0.5
	var facing := skeleton.global_basis.z.slide(Vector3.UP).normalized()  # the model's front is +Z
	for k in 2:
		var pos := p0 if k == 0 else p1
		var out := (pos - mid).slide(Vector3.UP).normalized()
		var upper := facing + out * (clap_splay + clap_wide * clap_open) + Vector3.DOWN * clap_dip
		_align(skeleton, _arms[k], upper.normalized(), clap, world)
		var folded := facing * 0.6 - out * clap_fold
		var fore := folded.lerp(facing + out * 0.9, clap_open)
		if k < _noodles.size():
			for bone: int in _noodles[k]:
				_align(skeleton, bone, fore.normalized(), clap, world)
	if _head >= 0 and clap_nod != 0.0:
		_turn_bone(skeleton, _head, Quaternion(Vector3.RIGHT, clap_nod * clap), look_pivot)


## Which side (along `across`) the lead arm is on: the right arm, unless the
## target is well off to his left (or as `reach_lead` says).
func _lead_side(skeleton: Skeleton3D, chest_at: Vector3, across: Vector3) -> float:
	if signf(reach_lead.dot(across)) != 0.0:
		return signf(reach_lead.dot(across))
	var right := skeleton.global_transform * skeleton.get_bone_global_pose(_right_arm).origin - chest_at if _right_arm >= 0 else Vector3.ZERO
	var facing := skeleton.global_basis.z  # the model's front is +Z
	var off := (reach_target - chest_at).normalized().dot(facing.cross(Vector3.UP).normalized())
	var side := signf(right.dot(across))
	if side == 0.0:
		side = 1.0
	return -side if off < -0.5 else side


## Twist the lead shoulder into a one-armed reach, leaning toward the target
## and tipping to that side (see `lunge`).
func _apply_lunge(skeleton: Skeleton3D, world: Quaternion) -> void:
	var chest_at := skeleton.global_transform * skeleton.get_bone_global_pose(_chest).origin
	var toward := reach_target - chest_at
	var d := Vector3(toward.x, 0.0, toward.z)
	if d.length() < 1e-3:
		return
	d = d.normalized()
	var across := Vector3.UP.cross(d)
	var s := _lead_side(skeleton, chest_at, across)
	# A turn about UP of -s moves the lead shoulder (at s * across) toward d;
	# about `across` tips the top toward d; about -s * d tips it to the lead side.
	var turn := Vector3.UP * -s * lunge_angles.x + across * lunge_angles.y - d * s * lunge_angles.z
	_apply(skeleton, _chest, turn * lunge, world)


## The head thrown back (`head_throw`) and trembling (`head_tremble`).
func _apply_throw(skeleton: Skeleton3D) -> void:
	if absf(head_throw) < 1e-4 and head_tremble < 1e-4:
		return
	var t := _tremble_time * TAU * head_tremble_hz
	var shake := Vector3(sin(t * 1.13 + 0.4), sin(t * 0.91 + 2.2), sin(t + 1.1)) * head_tremble
	var q := Quaternion(Vector3.RIGHT, -head_throw) * Quaternion.from_euler(shake)
	_turn_bone(skeleton, _head, q, look_pivot)


## Swing a bone on its joint so it points (along its length) `weight` of the
## way to world direction `dir`.
static func _align(skeleton: Skeleton3D, bone: int, dir: Vector3, weight: float, world: Quaternion) -> void:
	var along := (world * skeleton.get_bone_global_pose(bone).basis.orthonormalized().get_rotation_quaternion() * Vector3.UP).normalized()
	var axis := along.cross(dir)
	if axis.length() < 1e-5:
		return
	_apply(skeleton, bone, axis.normalized() * along.angle_to(dir) * weight, world)


## Turn the head on its gimbal, about the pivot inside the ball.
func _apply_look(skeleton: Skeleton3D, world: Quaternion, delta: float) -> void:
	var goal := look
	if _eyes >= 0:
		# The head goes `head_share` of the way, and further when the eyes
		# would run out of room.
		goal.x = _head_part(look.x, eye_max.x)
		goal.y = _head_part(look.y, eye_max.y)
	goal = (goal + Vector3(nod, 0.0, 0.0)).clamp(look_min, look_max)
	var w := TAU * look_hz
	# Keep both gaze springs stable even on slow frames.
	var steps := maxi(1, ceili(delta * 60.0))
	var dt := delta / steps
	for i in steps:
		_look_vel += (w * w * (goal - look_now) - 2.0 * look_damping * w * _look_vel) * dt
		look_now += _look_vel * dt
	# Axes in the skeleton's frame (X his left, Y up, Z his front), carried into
	# the head bone's own frame through its rest pose, so the turn follows
	# however the clip holds his head.
	if look_now.length() > 1e-4:
		_turn_bone(skeleton, _head, Quaternion(Vector3.UP, look_now.y) * Quaternion(Vector3.RIGHT, look_now.x) * Quaternion(Vector3.BACK, -look_now.z), look_pivot)
	if _eyes < 0:
		return
	var aim: Vector2
	var frame := Quaternion.IDENTITY
	var centre := Vector3.ZERO
	if look_target is Vector3:
		_target = look_target if not _has_target else _target.lerp(look_target, 1.0 - exp(-target_glide * delta))
		_has_target = true
		# Where the target is from the eyes, in the head's upright frame as
		# it's posed right now (X his left, Y up, Z his front).
		var rest := skeleton.get_bone_global_rest(_head).basis.get_rotation_quaternion()
		var head_rot := skeleton.get_bone_global_pose(_head).basis.orthonormalized().get_rotation_quaternion()
		frame = world * head_rot * rest.inverse()
		centre = skeleton.global_transform * skeleton.get_bone_global_pose(_eyes).origin
		var d := frame.inverse() * (_target - centre)
		aim = Vector2(atan2(-d.y, Vector2(d.x, d.z).length()), atan2(d.x, d.z))
		if absf(aim.y) > deg_to_rad(120.0):
			# Round behind: go the way the head is turning (or stay put).
			var side := look_now.y if absf(look_now.y) > deg_to_rad(5.0) else eyes_now.y
			if side != 0.0:
				aim.y = signf(side) * absf(aim.y)
	else:
		_has_target = false
		# No point to hold: cover what the head hasn't (yet), nod aside.
		aim = Vector2(look.x - (look_now.x - nod), look.y - look_now.y)
	aim = aim.clamp(eye_min, eye_max)
	var ew := TAU * eye_hz
	for i in steps:
		_eyes_vel += (ew * ew * (aim - eyes_now) - 2.0 * eye_damping * ew * _eyes_vel) * dt
		_eyes_vel = _eyes_vel.limit_length(eye_max_speed)
		eyes_now += _eyes_vel * dt
	var q := Quaternion(Vector3.UP, eyes_now.y) * Quaternion(Vector3.RIGHT, eyes_now.x)
	if eyes_now.length() > 1e-4:
		_turn_bone(skeleton, _eyes, q, 0.0)
	if _has_target:
		eye_aim_error = (frame * q * Vector3.BACK).angle_to(_target - centre)


## How much of a look the head takes: its share, or more if the eyes alone
## couldn't make up the rest.
func _head_part(want: float, eye_room: float) -> float:
	var part := want * head_share
	if absf(want - part) > eye_room * 0.85:
		part = want - signf(want) * eye_room * 0.85
	return part


## Turn a bone by `q` (axes in the skeleton's frame) on top of its pose, about
## a point `pivot` metres up from its origin (up as the skeleton stands).
static func _turn_bone(skeleton: Skeleton3D, bone: int, q: Quaternion, pivot: float) -> void:
	var rest := skeleton.get_bone_global_rest(bone).basis.get_rotation_quaternion()
	var rot := skeleton.get_bone_pose_rotation(bone)
	var turned := rot * (rest.inverse() * q * rest)
	skeleton.set_bone_pose_rotation(bone, turned.normalized())
	if pivot != 0.0:
		var p := (rest.inverse() * Vector3(0.0, pivot, 0.0)) * skeleton.get_bone_pose_scale(bone)
		skeleton.set_bone_pose_position(bone, skeleton.get_bone_pose_position(bone) + rot * p - turned * p)


## One step of a part's spring, written into `_s_off` / `_s_vel` (no array alloc).
## `push` is where acceleration throws it (the spring's resting offset);
## `turned` is the body's turn this frame, which the part lags behind.
func _step_spring(offset: Vector3, vel: Vector3, push: Vector3, turned: Vector3, hz: float, damping: float, limit: float, dt: float) -> void:
	var w := TAU * hz
	vel += (w * w * (push - offset) - 2.0 * damping * w * vel) * dt
	offset += vel * dt - turned
	if offset.length() > limit:
		offset = offset.limit_length(limit)
		vel *= 0.5
	_s_off = offset
	_s_vel = vel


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


## How much the body's acceleration still flings the arms about: none once
## they're held fully out for a spin (`arm_turn_share` down at 0.3).
func _fling_share() -> float:
	return clampf((arm_turn_share - 0.3) / 0.7, 0.0, 1.0)
