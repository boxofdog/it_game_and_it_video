extends SceneTree
## Check imported anatomy independently of material, split normals and clothing.
## The player mesh omits covered faces. Every remaining body point must match
## the plain villager, including its skin weights so both deform together.

func _initialize() -> void:
	var player := _body(load("res://assets/models/character_template/character_template.glb"))
	var villager := _body(load("res://assets/models/villager_template/villager_template.glb"))
	var mismatches := 0
	for point in player:
		if not villager.has(point) or villager[point] != player[point]:
			mismatches += 1
	print("Shared body: ", player.size(), " player points, ", villager.size(),
			" villager points, ", mismatches, " position or weight mismatches")
	quit(0 if mismatches == 0 and not player.is_empty() else 1)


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
