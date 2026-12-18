class_name PoseFade
extends SkeletonModifier3D
## Holds a pose captured in world space over whatever the skeleton is doing,
## fading it out over `duration` seconds, then removes itself. The ragdoll
## uses it so getting up blends from where the body actually lay into the
## get-up clip. Add it to the skeleton last, so it has the final say.

## Bone index -> that bone's world transform to start from.
var poses: Dictionary = {}
var duration := 0.35
var _t := 0.0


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
	var bones := poses.keys()
	bones.sort()  # parents before children (as the rig lists them)
	for b: int in bones:
		var held: Transform3D = to_skeleton * (poses[b] as Transform3D)
		var now := sk.get_bone_global_pose(b)
		sk.set_bone_global_pose(b, now.interpolate_with(held, w))
