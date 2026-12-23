class_name StuffPose
extends SkeletonModifier3D
## The Imp cramming something into his face (VoidStash), laid over whatever
## he's doing: his head ducks and bows until `spot` faces his fist, and the arm
## shoves up from his belly toward it (`push`) until it's straight. His arms
## are shorter than his head is wide, so mostly the fist never gets there: the
## arm never stretches, his face takes the rest in itself (owner's brief).
## Runs just before HeadGuard, which lets this arm at his face meanwhile.

## How far into it he is (0 not at all .. 1), and how much of the arm's part
## in it is over (1: it hangs free again, his head still at it).
var amount := 0.0
var let_go := 0.0
## How far through the shove his fist is: 0 down by his belly .. 1 arm straight.
var push := 0.0
## The spot on his face, as a direction from the middle of his head (the
## skeleton's frame, head upright: X his left, Y up, Z his front).
var spot := Vector3.BACK
## Which arm: "L" or "R".
var side := "R"
## His head knocked this far (metres) along the shove.
var knock := 0.0

## How far (metres) his head ducks, down and back; how far under level the
## spot has to face for the arm to push up into it (radians); and how much of
## the spot's own turn to the side it keeps.
var duck := Vector3(0.0, -0.05, -0.085)
var bow := deg_to_rad(22.0)
var keep_side := 0.6
## Where the fist starts from its shoulder (metres, X toward the middle), and
## how far the shoulder follows it up.
var low := Vector3(0.02, -0.09, 0.22)
var shrug := 0.06

var _head := -1
var guard: HeadGuard
var _arm: Array[int] = []  # shoulder to hand
## This frame's spot on his face, in the skeleton's space, which way it faces,
## and how straight the arm is (1 = fully; for tests and tuning).
var at := Vector3.ZERO
var facing := Vector3.BACK
var straight := 0.0


func setup(head_guard: HeadGuard, new_spot: Vector3) -> void:
	guard = head_guard
	spot = new_spot
	side = "L" if spot.x > 0.14 else "R"
	var sk := get_skeleton()
	_head = sk.find_bone("head")
	_arm.clear()
	for b: String in ["upper_arm", "forearm", "forearm_mid", "forearm_end", "hand"]:
		_arm.append(sk.find_bone(b + "." + side))


func _process_modification() -> void:
	var sk := get_skeleton()
	if _head < 0 or _arm.has(-1):
		return
	# The head offers him the spot.
	var across := atan2(spot.x, spot.z) * keep_side
	var up := minf(asin(spot.y), -bow)
	var to := Vector3(sin(across) * cos(up), sin(up), cos(across) * cos(up))
	var axis := spot.cross(to)
	if axis.length() > 1e-4:
		FollowThrough._turn_bone(sk, _head, Quaternion(axis.normalized(), spot.angle_to(to) * amount), 0.09)
	_shift(sk, _head, duck * amount + Vector3(0.0, 0.8, -0.6) * knock)
	var pose := sk.get_bone_global_pose(_head)
	var turned := pose.basis.orthonormalized() * sk.get_bone_global_rest(_head).basis.orthonormalized().inverse()
	var radius := guard.head_ball_radius()
	facing = (turned * spot).normalized()
	at = pose * Vector3(0.0, radius, 0.0) + facing * radius
	guard.spare = side if let_go < 1.0 else ""
	if amount * (1.0 - let_go) > 1e-3:
		_reach(sk, amount * (1.0 - let_go))


## The arm bent evenly, its fist `push` of the way from low by his belly to as
## near the spot as it gets.
func _reach(sk: Skeleton3D, weight: float) -> void:
	var way := 1.0 if side == "L" else -1.0
	var lengths: Array[float] = []
	var whole := 0.0
	for i in _arm.size():
		var from := sk.get_bone_global_pose(_arm[i]).origin
		lengths.append(from.distance_to(sk.get_bone_global_pose(_arm[i + 1]).origin if i + 1 < _arm.size() else guard.fist(side)))
		whole += lengths[-1]
	var shoulder := sk.get_bone_global_pose(_arm[0]).origin
	var goal: Vector3 = at + facing * (guard.fist_radius(side) - guard.press)
	var lift := (goal - shoulder).normalized()
	var gap := shoulder.distance_to(goal)
	var slide := clampf(gap - whole, 0.0, shrug)  # the shoulder only helps when the arm's straight already
	var top := shoulder + lift * minf(whole + slide, gap)
	var bottom := shoulder + Vector3(-way * low.x, low.y, low.z)
	var aim := bottom.lerp(top, push)
	_shift(sk, _arm[0], lift * slide * push * weight)
	shoulder = sk.get_bone_global_pose(_arm[0]).origin
	var far := minf(shoulder.distance_to(aim), whole)
	straight = far / whole
	# How much each joint bends for the ends to be that far apart.
	var little := 0.0
	var lots := deg_to_rad(75.0)
	for step in 16:
		var bend := (little + lots) * 0.5
		if _chord(lengths, bend).length() > far:
			little = bend
		else:
			lots = bend
	var chord := _chord(lengths, little)
	var along := (aim - shoulder).normalized()
	var bulge := Vector3(way, -0.6, -0.2).slide(along).normalized()  # elbow out and down
	var world := sk.global_basis.orthonormalized().get_rotation_quaternion()
	for i in _arm.size():
		var a := -chord.angle() - little * i
		FollowThrough._align(sk, _arm[i], world * (along * cos(a) + bulge * sin(a)), weight, world)


## End to end of an arm whose joints each bend by `bend` (flat, first part
## along X).
func _chord(lengths: Array[float], bend: float) -> Vector2:
	var sum := Vector2.ZERO
	for i in lengths.size():
		sum += Vector2.from_angle(-bend * i) * lengths[i]
	return sum


## Slide a bone by `by` (the skeleton's space).
func _shift(sk: Skeleton3D, bone: int, by: Vector3) -> void:
	var parent := sk.get_bone_parent(bone)
	var frame := sk.get_bone_global_pose(parent).basis if parent >= 0 else Basis()
	sk.set_bone_pose_position(bone, sk.get_bone_pose_position(bone) + frame.inverse() * by)
