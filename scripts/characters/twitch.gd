class_name Twitch
extends SkeletonModifier3D
## Sporadic twitching on top of whatever is playing (a subjugated villager's).
## Every so often the head snaps to a new angle on its ball joint (the "skull"
## bone at the ball's centre: the ball spins in place, so it can cock and twist
## unnaturally far without the chest feeling it), holds it, trembling, then
## snaps to another or back upright. With a twitch the torso may jerk (a hitch
## of the shoulders, a flinch, a wrench round) and an arm may flick, flopping
## on the FollowThrough's loose springs. Runs before the FollowThrough, which
## sees the torso's jerk as the body moving, so head and arms lag it too.
## `amount` (0..1) scales it all; the owner of the skeleton eases it in and out.
## Rigs without a skull bone keep their head still (only a ball joint is safe).

var amount := 0.0
## Seconds between twitches (each wait random within).
var gap := Vector2(0.3, 1.5)
## How far the head goes, in degrees: a cock tips it toward a shoulder, a
## twist turns it round, a crick pitches it up or down.
var cock_deg := 38.0
var twist_deg := 55.0
var crick_deg := 22.0
## Chance a twitch snaps the head back upright instead of somewhere new.
var upright_chance := 0.2
## The head's snap: a quick spring with a little overshoot.
var head_hz := 9.0
var head_damping := 0.45
## A fine tremble while it holds an angle (degrees, Hz).
var tremor_deg := 1.2
var tremor_hz := 11.0
## Torso jerk: chance per twitch, kick (radians a second) and its spring.
var jerk_chance := 0.6
var jerk := 5.5
var jerk_hz := 6.0
var jerk_damping := 0.3
## Arm flick: chance per twitch and kick (radians a second), sent to the
## FollowThrough's arm springs (`follow`).
var flick_chance := 0.7
var flick := 5.0
var follow: FollowThrough
## Where the head is on its ball joint now (pitch, yaw, roll in radians, in
## the head's own frame) and twitches so far (for tests and tuning).
var head_now := Vector3.ZERO
var torso_now := Vector3.ZERO
var twitches := 0
var rng := RandomNumberGenerator.new()

var _skull := -1
var _chest := -1
var _goal := Vector3.ZERO
var _head_vel := Vector3.ZERO
var _torso_vel := Vector3.ZERO
var _wait := 0.0
var _time := 0.0


func _ready() -> void:
	var skeleton := get_skeleton()
	if skeleton:
		_skull = skeleton.find_bone("skull")
		_chest = skeleton.find_bone("chest")


func _process_modification_with_delta(delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null or delta <= 0.0:
		return
	if amount <= 0.0 and head_now.length() < 1e-4 and torso_now.length() < 1e-4:
		_goal = Vector3.ZERO
		_head_vel = Vector3.ZERO
		_torso_vel = Vector3.ZERO
		_wait = 0.0
		return
	_time += delta
	_wait -= delta
	if amount > 0.0 and _wait <= 0.0:
		_fire(skeleton)
		_wait = rng.randf_range(gap.x, gap.y)
	var t := _time * TAU * tremor_hz
	var tremble := Vector3(sin(t), sin(t * 1.31 + 1.7), sin(t * 0.77 + 0.4)) * deg_to_rad(tremor_deg) * minf(_goal.length() * 4.0, 1.0)
	var goal := (_goal + tremble) * amount
	var steps := maxi(1, ceili(delta * 120.0))  # the stiff snap stays stable on slow frames
	var dt := delta / steps
	var hw := TAU * head_hz
	var jw := TAU * jerk_hz
	for i in steps:
		_head_vel += (hw * hw * (goal - head_now) - 2.0 * head_damping * hw * _head_vel) * dt
		head_now += _head_vel * dt
		_torso_vel += (-jw * jw * torso_now - 2.0 * jerk_damping * jw * _torso_vel) * dt
		torso_now += _torso_vel * dt
	var world := skeleton.global_basis.orthonormalized().get_rotation_quaternion()
	if _chest >= 0:
		FollowThrough._apply(skeleton, _chest, world * torso_now, world)
	if _skull >= 0:
		# In the head's frame (X his left, Y up, Z his front) as the clip holds
		# it, about the ball's centre (the skull bone's origin).
		FollowThrough._turn_bone(skeleton, _skull, Quaternion(Vector3.UP, head_now.y) * Quaternion(Vector3.RIGHT, head_now.x) * Quaternion(Vector3.BACK, -head_now.z), 0.0)


func _fire(skeleton: Skeleton3D) -> void:
	twitches += 1
	if _goal != Vector3.ZERO and rng.randf() < upright_chance:
		_goal = Vector3.ZERO
	else:
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var cock := deg_to_rad(cock_deg)
		var twist := deg_to_rad(twist_deg)
		var crick := deg_to_rad(crick_deg) * rng.randf_range(-1.0, 1.0)
		match rng.randi() % 3:
			0:  # a cock toward one shoulder
				_goal = Vector3(crick * 0.5, rng.randf_range(-0.2, 0.2) * twist, side * rng.randf_range(0.55, 1.0) * cock)
			1:  # a twist round
				_goal = Vector3(crick * 0.5, side * rng.randf_range(0.5, 1.0) * twist, rng.randf_range(-0.3, 0.3) * cock)
			_:  # both, wrenched
				_goal = Vector3(crick, side * rng.randf_range(0.4, 0.9) * twist, -side * rng.randf_range(0.4, 0.9) * cock)
	if rng.randf() < jerk_chance:
		# A hitch (roll), a wrench (twist) or a flinch (pitch), mostly the first.
		var axis := Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.8, 0.8), rng.randf_range(-1.0, 1.0))
		_torso_vel += axis.normalized() * jerk * amount
	if follow and rng.randf() < flick_chance:
		var world := skeleton.global_basis.orthonormalized().get_rotation_quaternion()
		var swing := Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)).normalized()
		follow.flick(rng.randi() % 2, world * swing * flick * amount)
