class_name StairContacts
extends SkeletonModifier3D
## Fit the animated limb tips to the treads after follow-through. Spread the
## adjustment over the limb so the wrist/ankle never detaches from its mesh.
var run: WorldGrid.StairRun
var climbing := false


func _process_modification() -> void:
	if not run:
		return
	var sk := get_skeleton()
	for side in [".L", ".R"]:
		_fit(sk, sk.find_bone("foot" + side), false)
		_fit(sk, sk.find_bone("hand" + side), true)


func _fit(sk: Skeleton3D, tip: int, hand: bool) -> void:
	if tip < 0:
		return
	var pose := sk.global_transform * sk.get_bone_global_pose(tip)
	var point := pose * Vector3(0, 0.072, 0) if hand else pose.origin
	var radius := 0.08 if hand else 0.035
	var width := run.depth * 0.38
	var ground := run.height(point, radius + width, width)
	var dy := ground + radius - point.y
	if hand and climbing:
		# Settle a reaching fist onto its tread, leaving the high swing free.
		dy = maxf(dy, -0.10 * (1.0 - smoothstep(0.10, 0.23, -dy)))
	else:
		dy = maxf(dy, 0.0)
	if is_zero_approx(dy):
		return
	var joint := sk.get_bone_parent(tip)
	if joint < 0:
		return
	var shift := sk.global_basis.inverse() * (Vector3.UP * dy)
	var parent := sk.get_bone_parent(joint)
	if parent >= 0:
		var local := sk.get_bone_global_pose(parent).basis.inverse() * shift
		sk.set_bone_pose_position(joint, sk.get_bone_pose_position(joint) + local * 0.5)
		shift *= 0.5
	var rest := sk.get_bone_global_pose(joint).basis.inverse() * shift
	sk.set_bone_pose_position(tip, sk.get_bone_pose_position(tip) + rest)
