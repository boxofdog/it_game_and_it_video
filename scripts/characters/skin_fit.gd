class_name SkinFit
## Where a skinned model's vertices sit at rest, grouped by the bone that
## carries each most. Shared by the ragdoll's fitted shapes, the body's
## collision (CharacterMotor) and the hands' grip (GlbCharacterVisual), so
## all of them follow the art when it's reshaped.


## Every skinned vertex of the meshes under `sk`, at rest in skeleton space:
## {skeleton bone index: PackedVector3Array}, each vertex under the bone with
## the strongest weight on it.
static func points_by_bone(sk: Skeleton3D) -> Dictionary:
	var points := {}
	for node in sk.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.skin == null or mi.mesh == null:
			continue
		var binds: Array[int] = []
		var bind_xf: Array[Transform3D] = []
		for k in mi.skin.get_bind_count():
			var bone := mi.skin.get_bind_bone(k)
			if bone < 0:
				bone = sk.find_bone(mi.skin.get_bind_name(k))
			binds.append(bone)
			bind_xf.append(sk.get_bone_global_rest(bone) * mi.skin.get_bind_pose(k) if bone >= 0 else Transform3D())
		for surface in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(surface)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones = arrays[Mesh.ARRAY_BONES]
			var weights = arrays[Mesh.ARRAY_WEIGHTS]
			if bones == null or weights == null or verts.is_empty():
				continue
			var per := (bones as PackedInt32Array).size() / verts.size()
			for v in verts.size():
				var best := 0
				for w in per:
					if weights[v * per + w] > weights[v * per + best]:
						best = w
				var k: int = bones[v * per + best]
				if k >= binds.size() or binds[k] < 0:
					continue
				var b := binds[k]
				if not points.has(b):
					points[b] = PackedVector3Array()
				points[b].append(bind_xf[k] * verts[v])
	return points


## The middle of the box round `points`.
static func middle(points: PackedVector3Array) -> Vector3:
	var lo := points[0]
	var hi := points[0]
	for q in points:
		lo = lo.min(q)
		hi = hi.max(q)
	return (lo + hi) * 0.5
