class_name PoseFade
extends SkeletonModifier3D
## Holds a pose captured in world space over whatever the skeleton is doing,
## fading it out over `duration` seconds, then removes itself. The ragdoll
## uses it so getting up blends from where the body actually lay into the
## get-up clip. Add it to the skeleton last, so it has the final say.

## Bone index -> that bone's world transform to start from.
var poses: Dictionary = {}:
	set(v):
		poses = v
		_bones = poses.keys()
		_bones.sort()  # parents before children (as the rig lists them)
var floor_y := -INF
var duration := 0.35
var _t := 0.0
var _bones: Array = []


## How much of the held pose is still showing (1 .. 0).
func weight() -> float:
	return 1.0 - smoothstep(0.0, duration, _t)


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	_t += delta
	var w := weight()
	if w <= 0.0:
		queue_free.call_deferred()
		return
	var to_skeleton := sk.global_transform.affine_inverse()
	for b: int in _bones:
		var held: Transform3D = to_skeleton * (poses[b] as Transform3D)
		var now := sk.get_bone_global_pose(b)
		sk.set_bone_global_pose(b, now.interpolate_with(held, w))
	# A wrist can swing below both endpoints as a folded arm opens. Swivel
	# at the shoulder to skim the floor, keeping the whole arm connected.
	for side in ["L", "R"]:
		_clear_hand(sk, side)


func _clear_hand(sk: Skeleton3D, side: String) -> void:
	var hand := sk.find_bone("hand." + side)
	var arm := sk.find_bone("upper_arm." + side)
	if hand < 0 or arm < 0:
		return
	# The fist is centred halfway down the template's hand bone.
	var fist := sk.global_transform * (sk.get_bone_global_pose(hand) * (Vector3.UP * 0.072))
	var height := floor_y + 0.053
	if fist.y >= height:
		return
	var shoulder := sk.global_transform * sk.get_bone_global_pose(arm)
	var reach := fist - shoulder.origin
	var y := height - shoulder.origin.y
	var target := reach.slide(Vector3.UP).normalized() * sqrt(maxf(0.0, reach.length_squared() - y * y))
	target.y = y
	shoulder.basis = Basis(Quaternion(reach.normalized(), target.normalized())) * shoulder.basis
	sk.set_bone_global_pose(arm, sk.global_transform.affine_inverse() * shoulder)
