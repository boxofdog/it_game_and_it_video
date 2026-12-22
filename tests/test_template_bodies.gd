extends SceneTree
## Check imported anatomy independently of material, split normals and clothing.
## The player mesh omits covered faces. Every remaining body point must match
## the plain villager, including its skin weights so both deform together. And
## the villager shares the whole animation set: every clip and face key
## (blink, scowl, cheery, annoyed, subjugated, spin_smear, squint_r, wide, sad) the Imp has (assets/models/README.md).
## Subjugated arms hang straight down. The head ball is on a ball joint.

func _initialize() -> void:
	var player := _body(load("res://assets/models/character_template/character_template.glb"))
	var villager := _body(load("res://assets/models/villager_template/villager_template.glb"))
	var mismatches := 0
	for point in player:
		if not villager.has(point) or villager[point] != player[point]:
			mismatches += 1
	print("Shared body: ", player.size(), " player points, ", villager.size(),
			" villager points, ", mismatches, " position or weight mismatches")
	var imp_clips := _clips(load("res://assets/models/character_template/character_template.glb"))
	var villager_clips := _clips(load("res://assets/models/villager_template/villager_template.glb"))
	var missing := imp_clips.filter(func(c): return not villager_clips.has(c))
	print("Shared clips: ", imp_clips.size(), " the Imp's, villager missing ", missing)
	var keys := _face_keys(load("res://assets/models/villager_template/villager_template.glb"))
	var imp_keys := _face_keys(load("res://assets/models/character_template/character_template.glb"))
	print("Villager face keys: ", keys, "; the Imp's: ", imp_keys)
	var ok := mismatches == 0 and not player.is_empty() and missing.is_empty() and imp_clips.has("stomp_walk")
	for k in ["blink", "scowl", "cheery", "annoyed", "subjugated", "spin_smear", "splay", "spin_ring", "sub_wince", "sub_blink", "squint_r", "wide", "sad"]:
		ok = ok and keys.has(k) and imp_keys.has(k)
	# Subjugated arms are slack (owner: totally loose, not held plumb): hanging
	# down at its sides, lower than the rest pose's A, the game's loose springs
	# swinging them.
	var hang: Vector2 = await _arm_hang(load("res://assets/models/villager_template/villager_template.glb"))
	print("Subjugated arms hang slack (shoulder to hand off straight down): standing at most %.1f deg, walking at most %.1f deg" % [hang.x, hang.y])
	ok = ok and hang.x < 30.0 and hang.y < 30.0
	# The head is a ball joint: the skull turns the ball about its own centre,
	# so a wrenched head (50 deg round, 40 deg cocked) moves nothing else and
	# the ball stays where it sat (its surface spins in place: no gap opens).
	for path in ["res://assets/models/character_template/character_template.glb", "res://assets/models/villager_template/villager_template.glb"]:
		var j := _ball_joint(load(path))
		print("%s wrenched head: the rest of the body moves %.1f mm, the ball shifts %.1f cm, the face swings %.0f cm" % [path.get_file(), j.x * 1000, j.y * 100, j.z * 100])
		ok = ok and j.x < 0.001 and j.y < 0.015 and j.z > 0.1
	quit(0 if ok else 1)


## Turn the skull (50 deg round, 40 deg cocked) at rest and compare the
## skinned mesh: (most any vertex not on the skull moves, how far the middle
## of the skull's own vertices shifts, most any vertex on it moves) in metres.
func _ball_joint(scene: PackedScene) -> Vector3:
	var model := scene.instantiate()
	root.add_child(model)
	var sk := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var skull := sk.find_bone("skull")
	if skull < 0:
		model.free()
		return Vector3(INF, INF, 0.0)
	var before := _skinned(sk, skull)
	FollowThrough._turn_bone(sk, skull, Quaternion(Vector3.UP, deg_to_rad(50.0)) * Quaternion(Vector3.BACK, deg_to_rad(40.0)), 0.0)
	var after := _skinned(sk, skull)
	var other := 0.0
	var on := 0.0
	var box_a := AABB()
	var box_b := AABB()
	var first := true
	for i in before[0].size():
		var moved: float = (after[0][i] - before[0][i]).length()
		if before[1][i] < 0.001:
			other = maxf(other, moved)
		else:
			on = maxf(on, moved)
			if before[1][i] > 0.999:
				box_a = AABB(before[0][i], Vector3.ZERO) if first else box_a.expand(before[0][i])
				box_b = AABB(after[0][i], Vector3.ZERO) if first else box_b.expand(after[0][i])
				first = false
	model.free()
	return Vector3(other, (box_a.get_center() - box_b.get_center()).length(), on)


## Whether bone `b` is `top` or rides it.
static func _under(sk: Skeleton3D, b: int, top: int) -> bool:
	while b >= 0:
		if b == top:
			return true
		b = sk.get_bone_parent(b)
	return false


## Every skinned vertex (as posed now) and its weight on `bone` (and the
## bones riding it).
func _skinned(sk: Skeleton3D, bone: int) -> Array:
	var points := PackedVector3Array()
	var on := PackedFloat32Array()
	for node in sk.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.skin == null:
			continue
		var xf: Array[Transform3D] = []
		var ids: Array[int] = []
		for k in mi.skin.get_bind_count():
			var b := mi.skin.get_bind_bone(k)
			if mi.skin.get_bind_name(k) != &"":
				b = sk.find_bone(mi.skin.get_bind_name(k))
			ids.append(b)
			xf.append(sk.get_bone_global_pose(b) * mi.skin.get_bind_pose(k))
		for surface in mi.mesh.get_surface_count():
			var a: Array = mi.mesh.surface_get_arrays(surface)
			var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
			var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			var per := bones.size() / maxi(verts.size(), 1)
			for v in verts.size():
				var p := Vector3.ZERO
				var mine := 0.0
				for j in per:
					p += xf[bones[v * per + j]] * verts[v] * w[v * per + j]
					if _under(sk, ids[bones[v * per + j]], bone):
						mine += w[v * per + j]
				points.append(p)
				on.append(mine)
	return [points, on]


## The most either arm (shoulder to hand) leans off straight down, in
## subjugated_idle (x) and subjugated_walk (y), sampled through each clip.
func _arm_hang(scene: PackedScene) -> Vector2:
	var model := scene.instantiate()
	root.add_child(model)
	var ap := model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var sk := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var worst := Vector2.ZERO
	for k in 2:
		var clip := "subjugated_idle" if k == 0 else "subjugated_walk"
		for full in ap.get_animation_list():
			if String(full).ends_with(clip):
				ap.play(full)
				var length := ap.current_animation_length
				for i in 24:
					ap.seek(length * i / 24.0, true)
					ap.advance(0.0)
					for side in ["L", "R"]:
						await process_frame
						var shoulder := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("upper_arm." + side)).origin
						var hand := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("hand." + side)).origin
						worst[k] = maxf(worst[k], rad_to_deg((hand - shoulder).angle_to(Vector3.DOWN)))
	model.queue_free()
	return worst


func _clips(scene: PackedScene) -> Array:
	var model := scene.instantiate()
	var player := model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var names := Array(player.get_animation_list()).map(func(n): return String(n).get_slice("|", String(n).get_slice_count("|") - 1))
	model.free()
	return names


func _face_keys(scene: PackedScene) -> Array:
	var model := scene.instantiate()
	var keys := []
	for m in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := (m as MeshInstance3D).mesh as ArrayMesh
		if mesh:
			for i in mesh.get_blend_shape_count():
				keys.append(String(mesh.get_blend_shape_name(i)))
	model.free()
	return keys


func _body(scene: PackedScene) -> Dictionary:
	var model := scene.instantiate()
	var body := model.find_child("Body", true, false) as MeshInstance3D
	var points := {}
	for surface in body.mesh.get_surface_count():
		# The player also has head and eye surfaces on Body.
		if body.mesh.surface_get_material(surface).resource_name != "Char_Body":
			continue
		var arrays := body.mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		for i in vertices.size():
			var skin := {}
			for j in range(i * 4, i * 4 + 4):
				if weights[j] > 0.0:
					skin[body.skin.get_bind_name(bones[j])] = weights[j]
			points[vertices[i]] = skin
	model.free()
	return points
