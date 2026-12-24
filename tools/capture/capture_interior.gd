extends "res://tools/capture/capture_base.gd"
## The Imp walks up to the range house's door and goes in, wanders the room (camera turned once to
## show the cutaway follow), and walks back out. 30 fps, real speed. The door's
## dip to black is drawn into the frames (it lives in the UI layer).

var _screen: ColorRect


func run() -> void:
	player.get_node("Controller").process_mode = Node.PROCESS_MODE_DISABLED
	still_villager()
	_screen = get_first_node_in_group(&"death_screen")
	var door: HouseDoor = main.find_child("FrontDoor", true, false)
	var out := door.global_basis.z
	player.teleport(door.global_position + out * 2.6 + Vector3.UP * 0.05)
	(cam as IsoCamera).snap_to_target()
	await settle(30)
	await _walk(-out, 60)
	door.enter(player)
	await _walk(Vector3.ZERO, 50)
	await _walk(Vector3.ZERO, 20)
	await _walk(Vector3(-1, 0, -1).normalized(), 70)
	await _walk(Vector3(1, 0, 0), 70)
	cam.set(&"_yaw_goal", cam.get(&"_yaw_goal") + deg_to_rad(90.0))
	await _walk(Vector3.ZERO, 50)
	await _walk(Vector3(0, 0, 1), 60)
	cam.set(&"_yaw_goal", cam.get(&"_yaw_goal") - deg_to_rad(90.0))
	await _walk(Vector3(-0.3, 0, 1).normalized(), 120)
	await _walk(Vector3.ZERO, 50)


## Steer `dir` for `frames` physics frames, saving every second one.
func _walk(dir: Vector3, frames: int) -> void:
	for i in frames:
		player.move_direction = dir if not player.frozen else Vector3.ZERO
		await process_frame
		await RenderingServer.frame_post_draw
		if i % 2 == 0:
			var img := world.get_texture().get_image()
			var dark := _screen.color.a if _screen else 0.0
			if dark > 0.0:
				var black := Image.create(img.get_width(), img.get_height(), false, img.get_format())
				black.fill(Color(0, 0, 0, dark))
				img.blend_rect(black, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i.ZERO)
			img.save_png("%s/frame_%04d.png" % [out_dir, frame])
			frame += 1
	player.move_direction = Vector3.ZERO
