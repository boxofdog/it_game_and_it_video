extends SkeletonModifier3D
## Layer paddling, windmilling and bracing over the current stride. Runs before
## stair contacts and HeadGuard so those still have final say over the limbs.

const DURATION := 1.1
const CATCH_RATE := TAU * 1.12
const PERCH_RATE := TAU / 2.3

var depth := 0.0
var teeter := 0.0
var elapsed := 0.0
var rock := 0.0
var perch := 0.0
var phase := 0.0
var _walls := [Plane(), Plane()]
var _pressure := [0.0, 0.0]
var _chest := -1
var _thigh_r := -1
var _shin_r := -1
var _wobble_bones: Array[int] = []  # lower_back, midsection, chest, head
var _side_bones: Array = []  # per side [sign_x, upper_arm, hand, shin, foot]


func _ready() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	_chest = sk.find_bone("chest")
	_thigh_r = sk.find_bone("thigh.R")
	_shin_r = sk.find_bone("shin.R")
	for joint in ["lower_back", "midsection", "chest", "head"]:
		_wobble_bones.append(sk.find_bone(joint))
	for side in [".L", ".R"]:
		_side_bones.append([
			1.0 if side == ".L" else -1.0,
			sk.find_bone("upper_arm" + side),
			sk.find_bone("hand" + side),
			sk.find_bone("shin" + side),
			sk.find_bone("foot" + side),
		])


func contact(side: int, wall: Plane, delta: float) -> void:
	var i := 0 if side == 1 else 1
	var goal := 0.0
	if wall.normal != Vector3.ZERO:
		_walls[i] = wall
		goal = 1.0 - smoothstep(0.36, 0.51, wall.distance_to(global_position))
	_pressure[i] = move_toward(_pressure[i], goal, delta * (15.0 if goal > _pressure[i] else 7.0))


func begin_teeter() -> void:
	elapsed = 0.0
	rock = 0.0
	teeter = DURATION


func update(immersion: float, speed: float, delta: float, holding: bool) -> void:
	depth = move_toward(depth, immersion, delta * 4.0)
	if holding and teeter <= 0.0:
		begin_teeter()
	if teeter > 0.0:
		elapsed += delta
		# Integrate the changing tempo so pressing closer never jumps phase.
		rock = fmod(rock + delta * lerpf(CATCH_RATE, PERCH_RATE, perch), TAU)
		teeter = maxf(0.4 if holding else 0.0, teeter - delta * (2.0 if speed > 0.8 else 1.0))
	perch = move_toward(perch, 1.0 if holding else 0.0, delta / (0.28 if holding else 0.16))
	phase = fmod(phase + delta * lerpf(5.0, 18.0, smoothstep(0.54, 1.0, depth)), TAU)


func balance_weight() -> float:
	return smoothstep(0.0, 0.4, teeter) * smoothstep(0.0, 0.15, elapsed)


func _process_modification() -> void:
	var water := smoothstep(0.0, 0.6, depth)
	var flail := balance_weight()
	if water + flail + _pressure[0] + _pressure[1] <= 0.0:
		return
	var sk := get_skeleton()
	if flail > 0.0:
		_wobble(sk, flail)
		if perch > 0.0:
			_lift_peg(sk, flail * smoothstep(0.15, 1.0, perch))
	# Turn the near shoulder forward, keeping it attached to the chest.
	var twist: float = (_pressure[1] - _pressure[0]) * 0.32
	if _chest >= 0 and absf(twist) > 0.001:
		var pose := sk.get_bone_global_pose(_chest)
		pose.basis = pose.basis.rotated(Vector3.UP, twist).rotated(Vector3.BACK, twist * 0.3)
		sk.set_bone_global_pose(_chest, pose)
	var panic := smoothstep(0.55, 0.95, depth)
	var active_arms := water + flail > 0.0
	var angle := phase if water > 0.0 else rock
	for i in _side_bones.size():
		var sb: Array = _side_bones[i]
		var sign_x: float = sb[0]
		var upper: int = sb[1]
		var hand: int = sb[2]
		if active_arms and upper >= 0 and hand >= 0:
			var swing := sign_x * sin(angle)
			var reach := sign_x * cos(angle)
			var target: Vector3
			if flail > water:
				target = Vector3(sign_x, 0.15 + swing * 1.2, reach * 1.3)
				# Throw both arms against the fall, one a beat behind the other.
				var sweep := rock - 0.35 + sign_x * 0.32
				var flutter := sin(sweep * 6.0) * 0.25
				var brace := Vector3(sign_x, 0.32 + 0.85 * cos(sweep) + flutter, -1.65 * sin(sweep))
				target = target.lerp(brace, perch)
			else:
				target = Vector3(sign_x, -0.25 + depth + panic * 0.65 + swing * (0.12 + panic * 1.55), 0.25 + reach * (0.25 + panic * 0.6))
			_aim(sk, upper, hand, target, maxf(water, flail))
		if _pressure[i] > 0.0 and upper >= 0 and hand >= 0:
			_brace(sk, upper, hand, _walls[i], _pressure[i])
		if water > 0.0 and sb[3] >= 0 and sb[4] >= 0:
			_high_step(sk, sb[3], sb[4], water)


# Fold the free peg behind him from the hip and knee, with a little
# counter-kick on each forward wobble. The left leg keeps its stance.
func _lift_peg(sk: Skeleton3D, weight: float) -> void:
	var kick := sin(rock - 0.4) + 0.16 * sin(rock * 5.0)
	if _thigh_r >= 0:
		var pose := sk.get_bone_global_pose(_thigh_r)
		pose.basis = pose.basis.rotated(Vector3.FORWARD, deg_to_rad(26.0) * weight)
		pose.basis = pose.basis.rotated(Vector3.RIGHT, deg_to_rad(43.0 + kick * 13.0) * weight)
		sk.set_bone_global_pose(_thigh_r, pose)
	if _shin_r >= 0:
		var pose := sk.get_bone_global_pose(_shin_r)
		pose.basis = pose.basis.rotated(Vector3.RIGHT, deg_to_rad(36.0) * weight)
		sk.set_bone_global_pose(_shin_r, pose)


# Linger near the tipping points. Each joint catches up a little later,
# then shivers as he tries to arrest the swing.
func _wobble(sk: Skeleton3D, weight: float) -> void:
	var catch_angle := 5.5 * lerpf(1.0, 0.65, minf(elapsed / DURATION, 1.0))
	var angle := rock
	var step := lerpf(0.4, 0.15, perch)
	for k in _wobble_bones.size():
		var bone := _wobble_bones[k]
		if bone >= 0:
			var swing := sin(angle)
			var hold := swing * (1.45 - 0.45 * swing * swing)
			var jiggle := sin(6.0 * angle) * swing * swing
			var bend := lerpf(catch_angle * swing, 13.0 * hold + 1.6 * jiggle, perch)
			if k == 3:  # head
				# Let the heavy head trail the chest, then tuck the chin
				# on the forward swing and tip it up on the backswing.
				var nod := sin(angle - 0.24)
				bend = perch * (19.0 * nod + 2.0 * jiggle)
			var pose := sk.get_bone_global_pose(bone)
			pose.basis = pose.basis.rotated(Vector3.RIGHT, deg_to_rad(bend) * weight)
			sk.set_bone_global_pose(bone, pose)
		angle -= step


# Fold the arm forward *along* the surface, even when facing diagonally
# into it. Reserve space for the fist and let the hand bob with the gait.
func _brace(sk: Skeleton3D, upper: int, hand: int, wall: Plane, pressure: float) -> void:
	var shoulder := sk.get_bone_global_pose(upper).origin
	var fist := sk.get_bone_global_pose(hand) * Vector3(0, CharacterVisual.FIST_OFFSET, 0)
	var normal := (sk.global_basis.transposed() * wall.normal).normalized()
	var along := Vector3.BACK.slide(normal).normalized()
	var room := wall.distance_to(sk.global_transform * shoulder) - 0.095
	var reach := maxf(0.01, (sk.global_basis * (fist - shoulder)).length())
	var toward := clampf(room / reach, -0.6, 0.48)
	var slope := clampf(fist.y - shoulder.y - 0.18, -0.55, -0.18)
	var forward := (along + Vector3.UP.slide(normal) * slope).normalized()
	_aim(sk, upper, hand, forward * sqrt(1.0 - toward * toward) - normal * toward, pressure)


# Swing from the shoulder, preserving the noodle's animated bend.
func _aim(sk: Skeleton3D, upper: int, hand: int, target: Vector3, weight: float) -> void:
	var pose := sk.get_bone_global_pose(upper)
	var fist := sk.get_bone_global_pose(hand) * Vector3(0, CharacterVisual.FIST_OFFSET, 0)
	var turn := Quaternion((fist - pose.origin).normalized(), target.normalized())
	pose.basis = Basis(Quaternion.IDENTITY.slerp(turn, weight)) * pose.basis
	sk.set_bone_global_pose(upper, pose)


# Use the clip's actual clearance as the envelope. A planted peg stays put
# even when the gait changes halfway through a step.
func _high_step(sk: Skeleton3D, shin: int, foot: int, weight: float) -> void:
	var clearance := sk.get_bone_global_pose(foot).origin.y
	var lift := smoothstep(0.04, 0.105, clearance) * weight
	var knee := sk.get_bone_global_pose(shin)
	knee.origin += Vector3(0, 0.044, 0.048) * lift
	sk.set_bone_global_pose(shin, knee)
	var peg := sk.get_bone_global_pose(foot)
	peg.origin += Vector3(0, 0.024, -0.036) * lift
	sk.set_bone_global_pose(foot, peg)
