extends RefCounted
## Call during skeleton_updated so the final modifiers are still applied.
## Base skin only. Returns INF when no skinned mesh was sampled.
static func lowest(sk: Skeleton3D) -> float:
	var lows := lowest_by_bone(sk).values()
	return lows.min() if not lows.is_empty() else INF


## The same, bone name -> the lowest point of the skin that mostly follows it.
## Empty when no skinned mesh was sampled.
static func lowest_by_bone(sk: Skeleton3D) -> Dictionary:
	var lows := {}
	for node in sk.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.skin == null:
			continue
		var xf: Array[Transform3D] = []
		var names: Array[String] = []
		for k in mi.skin.get_bind_count():
			var bone := mi.skin.get_bind_bone(k)
			if mi.skin.get_bind_name(k) != &"":
				bone = sk.find_bone(mi.skin.get_bind_name(k))
			if bone < 0 or bone >= sk.get_bone_count():
				return {}
			names.append(sk.get_bone_name(bone))
			xf.append(sk.global_transform * sk.get_bone_global_pose(bone) * mi.skin.get_bind_pose(k))
		for surface in mi.mesh.get_surface_count():
			var a: Array = mi.mesh.surface_get_arrays(surface)
			var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
			var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			if bones.is_empty() or bones.size() != w.size() or verts.is_empty():
				return {}
			var per := bones.size() / verts.size()
			for v in verts.size():
				var p := Vector3.ZERO
				var most := v * per
				for j in per:
					var i := v * per + j
					if bones[i] < 0 or bones[i] >= xf.size():
						return {}
					if w[i] > w[most]:
						most = i
					p += xf[bones[i]] * verts[v] * w[i]
				if not p.is_finite():
					return {}
				var part := names[bones[most]]
				lows[part] = minf(lows.get(part, INF), p.y)
	return lows
