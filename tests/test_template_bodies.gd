extends SceneTree
## Check imported anatomy independently of material, split normals and clothing.
## The player mesh omits covered faces. Every remaining body point must match
## the plain villager, including its skin weights so both deform together. And
## the villager shares the whole animation set: every clip and face key
## (blink, scowl, cheery, annoyed, subjugated) the Imp has (assets/models/README.md).
## Subjugated arms hang straight down.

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
	for k in ["blink", "scowl", "cheery", "annoyed", "subjugated"]:
		ok = ok and keys.has(k) and imp_keys.has(k)
	# Subjugated arms are dead weight: shoulder to hand plumb under the bowed
	# back while standing, swaying only a little while trudging.
	var hang: Vector2 = await _arm_hang(load("res://assets/models/villager_template/villager_template.glb"))
	print("Subjugated arms off plumb (shoulder to hand): standing at most %.1f deg, walking at most %.1f deg" % [hang.x, hang.y])
	ok = ok and hang.x < 8.0 and hang.y < 20.0
	quit(0 if ok else 1)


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
