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
	for yaw in [0, 45, 90, 135]:
		cam._yaw = deg_to_rad(yaw)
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
			var lag := cam.global_basis.inverse() * (anchor.global_position - cam._focus)
			var expected := Vector2(lag.x, -lag.y) * (2.0 * center.y * scale / cam.size)
			worst_motion = maxf(worst_motion, shown.distance_to(expected))
	print("Max target grid error (texels): ", worst_phase, ", display error (px): ", worst_motion)
	quit(0 if worst_phase < 0.001 and worst_motion < 0.005 else 1)
