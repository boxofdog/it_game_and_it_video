class_name HeadGuard
extends SkeletonModifier3D
## Keeps the hands and arms out of the head (owner request): after every
## other layer (the clip, FollowThrough's wobble and the head turning to look),
## any fist or arm joint that would sink into the head ball is swung back out
## by turning the whole arm on its shoulder ball joint, just far enough to rest
## on the surface. So hands can touch the head (a scratch) but never pass
## through the face. Shapes are balls, in the skeleton's space (metres).
##
## The head ball is measured from the meshes (head bone to the top of the
## tallest mesh, as for hats) unless head_radius is set; it works for any head
## roughly ball-shaped (animal heads too, near enough). The fists are measured
## from the skin that moves with each hand, so a reshaped fist still touches.

@export var enabled_guard := true
## Head ball radius; 0 = measure it (half the head bone's height to the top).
@export var head_radius := 0.0
## The noodle arm's thickness (radius), checked at each arm joint.
@export var arm_radius := 0.036
## Room left between the arm and the head, and how far a fist presses into it
## (so a touch reads as one, their outlines meeting).
@export var margin := 0.005
@export var press := 0.01
## The arm it leaves be for now ("L" or "R"): it's meant to go in his face
## (StuffPose).
var spare := ""

const ARM_CHAIN := ["forearm", "forearm_mid", "forearm_end"]
const SIDES := ["L", "R"]
const STEPS := 10

var _head := -1
var _arms := {}  # side -> {upper, parent, joints: [bone...], hand, fist: middle in the hand's space, fist_radius}
var _radius := 0.29
var pushes := 0  # frames a push was needed (for tests)
var deepest_before := 0.0  # the deepest an arm sank into the head before its push (for tests)
var deepest_after := 0.0  # and after (should stay 0)
var _worst_point := Vector3.ZERO


func _ready() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	_head = sk.find_bone("head")
	var skin := SkinFit.points_by_bone(sk)
	for side: String in SIDES:
		var upper := sk.find_bone("upper_arm." + side)
		var hand := sk.find_bone("hand." + side)
		if upper < 0 or hand < 0:
			continue
		var joints: Array[int] = []
		for b: String in ARM_CHAIN:
			var i := sk.find_bone(b + "." + side)
			if i >= 0:
				joints.append(i)
		_arms[side] = {"upper": upper, "parent": sk.get_bone_parent(upper), "joints": joints, "hand": hand}
		_arms[side].merge(_fit_fist(sk, hand, skin.get(hand, PackedVector3Array())))
	_radius = head_radius if head_radius > 0.0 else _measure_head(sk)


func _measure_head(sk: Skeleton3D) -> float:
	if _head < 0:
		return 0.0
	var top := -INF
	for mesh: MeshInstance3D in sk.find_children("*", "MeshInstance3D", true, false):
		top = maxf(top, (mesh.transform * mesh.get_aabb()).end.y)
	return maxf(0.0, (top - sk.get_bone_global_rest(_head).origin.y) * 0.5)


## The ball that best fits a hand's skin (`points`, at rest in skeleton space):
## its middle (in the hand bone's space) and its radius.
func _fit_fist(sk: Skeleton3D, hand: int, points: PackedVector3Array) -> Dictionary:
	if points.is_empty():
		return {"fist": Vector3(0, CharacterVisual.FIST_OFFSET, 0), "fist_radius": CharacterVisual.FIST_RADIUS}
	var box := AABB(points[0], Vector3.ZERO)
	for p in points:
		box = box.expand(p)
	return {"fist": sk.get_bone_global_rest(hand).affine_inverse() * SkinFit.middle(points), "fist_radius": (box.size.x + box.size.y + box.size.z) / 6.0}


## The head ball's centre, in skeleton space, as posed now.
func head_centre() -> Vector3:
	return get_skeleton().get_bone_global_pose(_head) * Vector3(0, _radius, 0)


func head_ball_radius() -> float:
	return _radius


## The middle of a side's fist now, in skeleton space, and its radius.
func fist(side: String) -> Vector3:
	return get_skeleton().get_bone_global_pose(_arms[side].hand) * (_arms[side].fist as Vector3)


func fist_radius(side: String) -> float:
	return _arms[side].fist_radius


## How deep each side's arm sinks into the head now (0 = clear).
func depth(side: String) -> float:
	return maxf(0.0, _worst(get_skeleton(), _arms[side], head_centre()))


func _process_modification() -> void:
	var sk := get_skeleton()
	if not enabled_guard or sk == null or _head < 0 or _radius <= 0.0:
		return
	var c := head_centre()
	var pushed := false
	for side: String in _arms:
		if side == spare:
			continue
		var arm: Dictionary = _arms[side]
		var boost := 1.0  # turns further when a step barely helps (a stretched chest skews them)
		var last := INF
		for step in STEPS:  # a few small steps settle it on the surface
			var pen := _worst(sk, arm, c)
			if pen > 0.6 * last:
				boost = minf(boost * 2.0, 32.0)
			last = pen
			if step == 0:
				deepest_before = maxf(deepest_before, pen)
			if pen <= 0.0 or step == STEPS - 1:
				deepest_after = maxf(deepest_after, pen)
				break
			pushed = true
			var j := sk.get_bone_global_pose(arm.upper).origin
			var a := _worst_point - j
			var b := c - j
			var axis := b.cross(a)
			if axis.length_squared() < 1e-10:  # pointing straight at the centre
				axis = Vector3.UP.cross(a) if absf(a.normalized().y) < 0.9 else Vector3.RIGHT.cross(a)
			# turning a about b x a moves it away from the centre; how fast it
			# gains distance per radian decides how far to turn (a Newton step)
			axis = axis.normalized()
			var out_dir := (_worst_point - c).normalized()
			var gain := maxf(axis.cross(a).dot(out_dir), 0.15 * a.length())
			var q := Quaternion(axis, minf(1.05 * boost * pen / maxf(gain, 0.005), 0.6))
			var parent_q := Quaternion.IDENTITY
			if arm.parent >= 0:
				parent_q = sk.get_bone_global_pose(arm.parent).basis.get_rotation_quaternion()
			var global_q := sk.get_bone_global_pose(arm.upper).basis.get_rotation_quaternion()
			sk.set_bone_pose_rotation(arm.upper, (parent_q.inverse() * q * global_q).normalized())
	if pushed:
		pushes += 1


## The deepest penetration of this arm into the head ball (sets `_worst_point`).
func _worst(sk: Skeleton3D, arm: Dictionary, c: Vector3) -> float:
	var hand_pose := sk.get_bone_global_pose(arm.hand)
	var fist: Vector3 = hand_pose * (arm.fist as Vector3)
	var best_d: float = _radius + arm.fist_radius - press - fist.distance_to(c)
	_worst_point = fist
	var base := _radius + arm_radius + margin
	for b: int in arm.joints:
		var pt := sk.get_bone_global_pose(b).origin
		var d := base - pt.distance_to(c)
		if d > best_d:
			best_d = d
			_worst_point = pt
	var wrist := hand_pose.origin
	var wd := base - wrist.distance_to(c)
	if wd > best_d:
		best_d = wd
		_worst_point = wrist
	return best_d
