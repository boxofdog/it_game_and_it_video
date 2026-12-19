class_name StairContacts
extends SkeletonModifier3D
## Fit the animated limb tips to the treads after follow-through. Spread the
## adjustment over the limb so the wrist/ankle never detaches from its mesh.
var run: WorldGrid.StairRun
var climbing := false
var _limbs: Array = []  # [tip, joint, parent, is_hand]


func _ready() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for side in [".L", ".R"]:
		for spec in [["foot" + side, false], ["hand" + side, true]]:
			var tip := sk.find_bone(spec[0])
			var joint := sk.get_bone_parent(tip) if tip >= 0 else -1
			if joint >= 0:
				_limbs.append([tip, joint, sk.get_bone_parent(joint), spec[1]])


func _process_modification() -> void:
	if not run or _limbs.is_empty():
		return
	var sk := get_skeleton()
	for limb: Array in _limbs:
		_fit(sk, limb[0], limb[1], limb[2], limb[3])


func _fit(sk: Skeleton3D, tip: int, joint: int, parent: int, hand: bool) -> void:
	var pose := sk.global_transform * sk.get_bone_global_pose(tip)
	var point := pose * Vector3(0, CharacterVisual.FIST_OFFSET, 0) if hand else pose.origin
	var radius := CharacterVisual.FIST_RADIUS if hand else 0.035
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
	var shift := sk.global_basis.inverse() * (Vector3.UP * dy)
	if parent >= 0:
		var local := sk.get_bone_global_pose(parent).basis.inverse() * shift
		sk.set_bone_pose_position(joint, sk.get_bone_pose_position(joint) + local * 0.5)
		shift *= 0.5
	var rest := sk.get_bone_global_pose(joint).basis.inverse() * shift
	sk.set_bone_pose_position(tip, sk.get_bone_pose_position(tip) + rest)
