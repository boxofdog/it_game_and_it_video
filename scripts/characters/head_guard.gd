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
## roughly ball-shaped (animal heads too, near enough).

@export var enabled_guard := true
## Head ball radius; 0 = measure it (half the head bone's height to the top).
@export var head_radius := 0.0
## Fist ball: radius, and how far its centre sits along the hand bone.
@export var fist_radius := 0.08
@export var fist_offset := 0.072
## The noodle arm's thickness (radius), checked at each arm joint.
@export var arm_radius := 0.036
## Room left between the hand and the head.
@export var margin := 0.005

const ARM_CHAIN := ["forearm", "forearm_mid", "forearm_end"]
const SIDES := ["L", "R"]
const STEPS := 10

var _head := -1
var _arms := {}  # side -> {upper, parent, joints: [bone...], hand}
var _radius := 0.29
var pushes := 0  # frames a push was needed (for tests)
var deepest_before := 0.0  # the deepest an arm sank into the head before its push (for tests)
var deepest_after := 0.0  # and after (should stay 0)


func _ready() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	_head = sk.find_bone("head")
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
	_radius = head_radius if head_radius > 0.0 else _measure_head(sk)


func _measure_head(sk: Skeleton3D) -> float:
	if _head < 0:
		return 0.0
	var top := -INF
	for mesh: MeshInstance3D in sk.find_children("*", "MeshInstance3D", true, false):
		top = maxf(top, (mesh.transform * mesh.get_aabb()).end.y)
	return maxf(0.0, (top - sk.get_bone_global_rest(_head).origin.y) * 0.5)


## The head ball's centre, in skeleton space, as posed now.
func head_centre() -> Vector3:
	return get_skeleton().get_bone_global_pose(_head) * Vector3(0, _radius, 0)


func head_ball_radius() -> float:
	return _radius


## How deep each side's arm sinks into the head now (0 = clear).
func depth(side: String) -> float:
	var worst := _worst(get_skeleton(), _arms[side], head_centre())
	return maxf(0.0, worst[0])


func _process_modification() -> void:
	var sk := get_skeleton()
	if not enabled_guard or sk == null or _head < 0 or _radius <= 0.0:
		return
	var pushed := false
	for side: String in _arms:
		var arm: Dictionary = _arms[side]
		var boost := 1.0  # turns further when a step barely helps (a stretched chest skews them)
		var last := INF
		for step in STEPS:  # a few small steps settle it on the surface
			var c := head_centre()
			var worst := _worst(sk, arm, c)
			var pen: float = worst[0]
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
			var a: Vector3 = worst[1] - j
			var b := c - j
			var axis := b.cross(a)
			if axis.length_squared() < 1e-10:  # pointing straight at the centre
				axis = Vector3.UP.cross(a) if absf(a.normalized().y) < 0.9 else Vector3.RIGHT.cross(a)
			# turning a about b x a moves it away from the centre; how fast it
			# gains distance per radian decides how far to turn (a Newton step)
			axis = axis.normalized()
			var out_dir: Vector3 = (worst[1] - c).normalized()
			var gain := maxf(axis.cross(a).dot(out_dir), 0.15 * a.length())
			var q := Quaternion(axis, minf(1.05 * boost * pen / maxf(gain, 0.005), 0.6))
			var parent_q := Quaternion.IDENTITY
			if arm.parent >= 0:
				parent_q = sk.get_bone_global_pose(arm.parent).basis.get_rotation_quaternion()
			var global_q := sk.get_bone_global_pose(arm.upper).basis.get_rotation_quaternion()
			sk.set_bone_pose_rotation(arm.upper, (parent_q.inverse() * q * global_q).normalized())
	if pushed:
		pushes += 1


## The deepest point of this arm inside the head ball: [depth, point].
func _worst(sk: Skeleton3D, arm: Dictionary, c: Vector3) -> Array:
	var best := [-INF, Vector3.ZERO]
	var fist := sk.get_bone_global_pose(arm.hand) * Vector3(0, fist_offset, 0)
	var pts := [[fist, fist_radius]]
	for b: int in arm.joints:
		pts.append([sk.get_bone_global_pose(b).origin, arm_radius])
	pts.append([sk.get_bone_global_pose(arm.hand).origin, arm_radius])
	for p: Array in pts:
		var d: float = _radius + p[1] + margin - (p[0] as Vector3).distance_to(c)
		if d > best[0]:
			best = [d, p[0]]
	return best
