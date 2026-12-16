extends SkeletonModifier3D
## Layer paddling, windmilling and bracing over the current stride. Runs before
## stair contacts and HeadGuard so those still have final say over the limbs.

const DURATION := 0.86

var depth := 0.0
var teeter := 0.0
var phase := 0.0
var _walls := [Plane(), Plane()]
var _pressure := [0.0, 0.0]


func contact(side: int, wall: Plane, delta: float) -> void:
	var i := 0 if side == 1 else 1
	var goal := 0.0
	if wall.normal != Vector3.ZERO:
		_walls[i] = wall
		goal = 1.0 - smoothstep(0.36, 0.51, wall.distance_to(global_position))
	_pressure[i] = move_toward(_pressure[i], goal, delta * (15.0 if goal > _pressure[i] else 7.0))


func update(immersion: float, speed: float, delta: float) -> void:
	depth = move_toward(depth, immersion, delta * 4.0)
	teeter = maxf(0.0, teeter - delta * (3.5 if speed > 0.8 else 1.0))
	phase = fmod(phase + delta * lerpf(5.0, 18.0, smoothstep(0.54, 1.0, depth)), TAU)


func balance_weight() -> float:
	return smoothstep(0.0, 0.32, teeter) * smoothstep(0.0, 0.12, DURATION - teeter)


func _process_modification() -> void:
	var water := smoothstep(0.0, 0.6, depth)
	var flail := balance_weight()
	if water + flail + _pressure[0] + _pressure[1] <= 0.0:
		return
	var sk := get_skeleton()
	if flail > 0.0:
		_wobble(sk, flail)
	# Turn the near shoulder forward, keeping it attached to the chest.
	var chest := sk.find_bone("chest")
	var twist: float = (_pressure[1] - _pressure[0]) * 0.32
	if chest >= 0 and absf(twist) > 0.001:
		var pose := sk.get_bone_global_pose(chest)
		pose.basis = pose.basis.rotated(Vector3.UP, twist).rotated(Vector3.BACK, twist * 0.3)
		sk.set_bone_global_pose(chest, pose)
	var panic := smoothstep(0.55, 0.95, depth)
	for side in [".L", ".R"]:
		var sign_x := 1.0 if side == ".L" else -1.0
		var angle := phase if water > 0.0 else (DURATION - teeter) * 15.0
		var swing := sign_x * sin(angle)
		var reach := sign_x * cos(angle)
		var target := Vector3(sign_x, -0.25 + depth + panic * 0.65 + swing * (0.12 + panic * 1.55), 0.25 + reach * (0.25 + panic * 0.6))
		if flail > water:
			target = Vector3(sign_x, 0.15 + swing * 1.2, reach * 1.3)
		if water + flail > 0.0:
			_aim(sk, side, target, maxf(water, flail))
		var i := 0 if sign_x > 0 else 1
		if _pressure[i] > 0.0:
			_brace(sk, side, _walls[i], _pressure[i])
		if water > 0.0:
			_high_step(sk, side, water)


# The hips stay planted. The chest catches up about three frames after
# the lower back, with a smaller second swing as he regains his balance.
func _wobble(sk: Skeleton3D, weight: float) -> void:
	var elapsed := DURATION - teeter
	var amplitude := deg_to_rad(5.5) * weight * (1.0 - 0.5 * elapsed / DURATION)
	var phase_x := elapsed * TAU * 2.45
	for joint in ["lower_back", "midsection", "chest"]:
		var bone := sk.find_bone(joint)
		if bone >= 0:
			var pose := sk.get_bone_global_pose(bone)
			pose.basis = pose.basis.rotated(Vector3.RIGHT, amplitude * sin(phase_x))
			sk.set_bone_global_pose(bone, pose)
		phase_x -= 0.4


# Fold the arm forward *along* the surface, even when facing diagonally
# into it. Reserve space for the fist and let the hand bob with the gait.
func _brace(sk: Skeleton3D, side: String, wall: Plane, pressure: float) -> void:
	var upper := sk.find_bone("upper_arm" + side)
	var hand := sk.find_bone("hand" + side)
	if upper < 0 or hand < 0:
		return
	var shoulder := sk.get_bone_global_pose(upper).origin
	var fist := sk.get_bone_global_pose(hand) * Vector3(0, 0.072, 0)
	var normal := (sk.global_basis.transposed() * wall.normal).normalized()
	var along := Vector3.BACK.slide(normal).normalized()
	var room := wall.distance_to(sk.global_transform * shoulder) - 0.095
	var reach := maxf(0.01, (sk.global_basis * (fist - shoulder)).length())
	var toward := clampf(room / reach, -0.6, 0.48)
	var slope := clampf(fist.y - shoulder.y - 0.18, -0.55, -0.18)
	var forward := (along + Vector3.UP.slide(normal) * slope).normalized()
	_aim(sk, side, forward * sqrt(1.0 - toward * toward) - normal * toward, pressure)


# Swing from the shoulder, preserving the noodle's animated bend.
func _aim(sk: Skeleton3D, side: String, target: Vector3, weight: float) -> void:
	var upper := sk.find_bone("upper_arm" + side)
	var hand := sk.find_bone("hand" + side)
	if upper < 0 or hand < 0:
		return
	var pose := sk.get_bone_global_pose(upper)
	var fist := sk.get_bone_global_pose(hand) * Vector3(0, 0.072, 0)
	var turn := Quaternion((fist - pose.origin).normalized(), target.normalized())
	pose.basis = Basis(Quaternion.IDENTITY.slerp(turn, weight)) * pose.basis
	sk.set_bone_global_pose(upper, pose)


# Use the clip's actual clearance as the envelope. A planted peg stays put
# even when the gait changes halfway through a step.
func _high_step(sk: Skeleton3D, side: String, weight: float) -> void:
	var shin := sk.find_bone("shin" + side)
	var foot := sk.find_bone("foot" + side)
	if shin < 0 or foot < 0:
		return
	var clearance := sk.get_bone_global_pose(foot).origin.y
	var lift := smoothstep(0.04, 0.105, clearance) * weight
	var knee := sk.get_bone_global_pose(shin)
	knee.origin += Vector3(0, 0.044, 0.048) * lift
	sk.set_bone_global_pose(shin, knee)
	var peg := sk.get_bone_global_pose(foot)
	peg.origin += Vector3(0, 0.024, -0.036) * lift
	sk.set_bone_global_pose(foot, peg)
