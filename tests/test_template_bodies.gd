extends SceneTree
## Check imported anatomy independently of material, split normals and clothing.
## The player mesh omits covered faces. Every remaining body point must match
## the plain villager, including its skin weights so both deform together. And
## the villager shares the whole animation set: every clip and face key
## (blink, scowl, cheery, annoyed) the Imp has (assets/models/README.md).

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
	for k in ["blink", "scowl", "cheery", "annoyed"]:
		ok = ok and keys.has(k) and imp_keys.has(k)
	quit(0 if ok else 1)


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
