extends "res://tools/capture/capture_base.gd"
## Subjugated, on the test villager beside the Imp (who can't be subjugated, so
## he stays plain as the contrast):
## first facing the camera, plain then subjugated (bowing over, the eyes
## drifting apart under sloping lids), into <out>/face/; then walking past
## side on at walking pace, stopping a moment and setting off again, plain
## then subjugated, into <out>/walk_plain/ and <out>/walk/. Prints crops for
## encode.sh. Inputs go straight to the motors, so every run is the same.


func run() -> void:
	player.get_node("Controller").process_mode = Node.PROCESS_MODE_DISABLED
	var villager := still_villager()
	var spawn := player.global_position
	var base := out_dir
	var depth := cam.global_basis.z.slide(Vector3.UP).normalized()  # toward the camera
	var left := -cam.global_basis.x.slide(Vector3.UP).normalized()

	# Faces.
	_place(player, spawn + left * -0.6)
	_place(villager, spawn + left * 0.6)
	face_camera(player)
	face_camera(villager)
	cam.target = player
	cam.snap_to_target()
	await settle(60)
	_into(base, "face")
	crop_around([player.global_position + Vector3.UP * 0.7, villager.global_position + Vector3.UP * 0.7], Vector2i(160, 90))
	await shoot(40, 2)
	_subjugate([villager], true)
	await shoot(120, 2)
	_subjugate([villager], false)
	await shoot(50, 2)

	# Walking past side on, plain then subjugated.
	for pass_ in [["walk_plain", false], ["walk", true]]:
		_subjugate([villager], pass_[1])
		_place(player, spawn - left * 2.5)
		_place(villager, spawn - left * 0.7)  # ahead of him on the same line
		await settle(40)
		_into(base, pass_[0])
		for leg in [[left, 100], [Vector3.ZERO, 70], [left, 80]]:
			for who: CharacterMotor in [player, villager]:
				who.sprinting = false
				who.move_direction = leg[0]
			await shoot(leg[1])
		for who: CharacterMotor in [player, villager]:
			who.move_direction = Vector3.ZERO
	_subjugate([villager], false)
	out_dir = base


func _place(who: CharacterMotor, at: Vector3) -> void:
	who.teleport(at)
	who.move_direction = Vector3.ZERO


func _subjugate(who: Array, on: bool) -> void:
	for m: CharacterMotor in who:
		m.visual.set(&"subjugated", on)


func _into(base: String, name: String) -> void:
	out_dir = "%s/%s" % [base, name]
	DirAccess.make_dir_recursive_absolute(out_dir)
	frame = 0
