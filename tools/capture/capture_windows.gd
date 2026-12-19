extends "res://tools/capture/capture_base.gd"
## Interior windows: a still of the room from the game camera (<out>/room.png),
## a peepshow walk (<out>/peek/, 30 fps, real speed: the Imp strolls along
## the far walls and the camera turns, so the views swing), and the cost of
## rendering the windows, printed: average wall-clock frame time and the GPU
## render time of the main view and each window, with the windows on and off.

func run() -> void:
	player.get_node("Controller").process_mode = Node.PROCESS_MODE_DISABLED
	still_villager()
	var door: HouseDoor = main.find_child("FrontDoor", true, false)
	var transit := InteriorTransit.find_or_make(door)
	await transit.enter(door, player)
	player.teleport(transit.inside.global_position + Vector3(0.6, 0.05, 0.6))
	face_camera(player)
	(cam as IsoCamera).snap_to_target()
	await settle(90)
	await process_frame
	await RenderingServer.frame_post_draw
	world.get_texture().get_image().save_png(out_dir + "/room.png")
	var windows := transit.inside.windows()
	for w in windows:
		w.viewport.get_texture().get_image().save_png("%s/%s.png" % [out_dir, w.name])
	into("peek")
	player.teleport(transit.inside.global_position + Vector3(1.6, 0.05, -0.4))
	(cam as IsoCamera).snap_to_target()
	await settle(30)
	await _walk(Vector3(-1, 0, 0), 100)
	await _walk(Vector3(0, 0, 1), 50)
	await _walk(Vector3(1, 0, 0), 100)
	cam.set(&"_yaw_goal", cam.get(&"_yaw_goal") - deg_to_rad(45.0))
	await _walk(Vector3.ZERO, 60)
	cam.set(&"_yaw_goal", cam.get(&"_yaw_goal") + deg_to_rad(45.0))
	await _walk(Vector3.ZERO, 60)
	into()
	var sun: DirectionalLight3D = main.find_child("Sun", true, false)
	transit.inside.set_process(false)  # it would re-show windows on drawn walls
	print("windows on : ", await _measure(windows, true))
	print("windows off: ", await _measure(windows, false))
	sun.shadow_enabled = false
	print("windows on, no sun shadows: ", await _measure(windows, true))
	sun.shadow_enabled = true
	transit.inside.set_process(true)
	await transit.leave(player)
	print("outdoors (main view only): ", await _measure([], false))


## Average wall-clock frame time and render times over 60 frames.
func _measure(windows: Array, on: bool) -> String:
	for w: InteriorWindow in windows:
		w.set_shown(on)
	var rids: Array[RID] = [world.get_viewport_rid()]
	for w: InteriorWindow in windows:
		if on:
			rids.append(w.viewport.get_viewport_rid())
	for r in rids:
		RenderingServer.viewport_set_measure_render_time(r, true)
	await settle(10)
	var gpu := []
	gpu.resize(rids.size())
	gpu.fill(0.0)
	var n := 60
	var start := Time.get_ticks_usec()
	for i in n:
		await process_frame
		for k in rids.size():
			gpu[k] += RenderingServer.viewport_get_measured_render_time_gpu(rids[k])
	var line := "frame %.0f ms, main view %.0f ms" % [(Time.get_ticks_usec() - start) / 1000.0 / n, gpu[0] / n]
	for k in range(1, rids.size()):
		line += ", %s %.0f ms" % [windows[k - 1].name, gpu[k] / n]
	return line


## Steer `dir` for `frames` physics frames, saving every second one.
func _walk(dir: Vector3, frames: int) -> void:
	for i in frames:
		player.move_direction = dir
		await process_frame
		await RenderingServer.frame_post_draw
		if i % 2 == 0:
			world.get_texture().get_image().save_png("%s/frame_%04d.png" % [out_dir, frame])
			frame += 1
	player.move_direction = Vector3.ZERO
