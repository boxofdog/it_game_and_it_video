extends SceneTree
## The target must keep the same low-res pixel phase as the camera follows.
## Restoring the display offset must recover the original smooth trajectory.

func _initialize() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i in 5: await process_frame
	var cam := main.find_child("IsoCamera", true, false) as IsoCamera
	cam.set_process(false)
	var anchor := Node3D.new()
	cam.get_parent().add_child(anchor)
	anchor.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam.target = anchor
	var center := cam.get_viewport().get_visible_rect().size * 0.5
	var worst_phase := 0.0
	var worst_motion := 0.0
	for drift in [Vector3.ZERO, Vector3(0.21, 0.07, -0.13)]:
		for yaw in [0, 45, 90, 135]:
			cam._yaw = deg_to_rad(yaw)
			cam.drift_offset = drift  # the idle drift must keep the pixel grid too
			for i in 90:
				var dir := Vector3(0.8, 0, -0.6)
				anchor.position = dir * (i * 4.0 / 60.0)
				cam._focus = anchor.position - dir * (0.65 * (1.0 - exp(-i * 0.1)))
				cam._update_transform()
				main._process(0.0)
				var projected := cam.unproject_position(anchor.global_position) - center
				worst_phase = maxf(worst_phase, projected.distance_to(projected.round()))
				var scale: float = main.pixel_scale
				var shown: Vector2 = projected * scale + main.game_view.position + Vector2.ONE * scale
				var lag := cam.global_basis.inverse() * (anchor.global_position - cam._focus - cam.drift_offset)
				var expected := Vector2(lag.x, -lag.y) * (2.0 * center.y * scale / cam.size)
				worst_motion = maxf(worst_motion, shown.distance_to(expected))
	print("Max target grid error (texels): ", worst_phase, ", display error (px): ", worst_motion)
	var ok := worst_phase < 0.001 and worst_motion < 0.005

	# Idle drift with the real player: none while moving, eases in after
	# standing still, stays slight and slow, settles quickly on moving.
	anchor.queue_free()
	cam.drift_offset = Vector3.ZERO
	var player: CharacterMotor = main.find_child("Player", true, false)
	player.get_node("Controller").process_mode = Node.PROCESS_MODE_DISABLED
	player.get_node("IdleFidgets").process_mode = Node.PROCESS_MODE_DISABLED
	cam.target = player
	cam._yaw = deg_to_rad(cam.yaw_degrees)
	cam._yaw_goal = cam._yaw
	cam.set_process(true)
	player.move_direction = Vector3(1, 0, 0)
	for i in 120: await physics_frame
	var moving_drift := cam.drift_offset.length()
	player.move_direction = Vector3.ZERO
	for i in int(60 * (cam.drift_delay - 1.0)): await physics_frame
	var early := cam.drift_offset.length()
	var peak := 0.0
	var fastest := 0.0
	var last := cam.drift_offset
	for i in int(60 * (cam.drift_ease_in + 12.0)):
		await physics_frame
		peak = maxf(peak, cam.drift_offset.length())
		fastest = maxf(fastest, (cam.drift_offset - last).length() * 60.0)
		last = cam.drift_offset
	player.move_direction = Vector3(1, 0, 0)
	for i in int(60 * (cam.drift_settle + 0.1)): await physics_frame
	var settled := cam.drift_offset.length()
	print("Idle drift: moving %.3f, before the delay %.3f, peak %.3f m, fastest %.3f m/s, after moving %.3f" % [moving_drift, early, peak, fastest, settled])
	ok = ok and moving_drift == 0.0 and early == 0.0 and peak > 0.08 and peak <= cam.drift_amount.length() + 0.001 and fastest < 0.25 and settled == 0.0
	print("ALL PASSED" if ok else "FAILED")
	quit(0 if ok else 1)
