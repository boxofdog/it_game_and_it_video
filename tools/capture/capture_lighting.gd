extends "res://tools/capture/capture_base.gd"
## One still per key of the day cycle (data/lighting/day_cycle.tres), from the
## game camera in front of the range house: the world clock is set to each
## key's time and the rig lights it, <out>/<HHMM>_<preset>.png. Run with
## --rendering-driver vulkan to see the mist and haze (Forward+ only).
## Optional second argument: times to shoot ("07:30,23:00"), any time of day.
## Third argument `close`: zoomed in on the Imp beside the villager instead
## (<HHMM>_close.png), to judge the characters' shading and shadows.

func run() -> void:
	var rig: LightingRig = get_first_node_in_group(LightingRig.GROUP)
	var clock: WorldClock = root.get_node("GameState").clock
	var shots := []  # [minute past midnight, file name]
	var args := OS.get_cmdline_user_args()
	if args.size() > 1 and args[1] != "" and args[1] != "-":
		for text in args[1].split(","):
			var minute := DayCycle.minute_of(text)
			shots.append([minute, DayCycle.text_of(minute).replace(":", "")])
	else:
		for key: Array in rig.day_cycle.timeline():
			shots.append([key[0], "%s_%s" % [DayCycle.text_of(key[0]).replace(":", ""), key[1].resource_path.get_file().get_basename()]])
	var close := args.size() > 2 and args[2] == "close"
	if close:
		var villager: Node3D = main.find_child("TestVillager", true, false)
		player.teleport(villager.global_position + Vector3(1.3, 0.05, 0.4))
		(cam as IsoCamera).zoom = 3.2
	else:
		# In front of the range house: house, trees, river and lake in view.
		var door: Node3D = main.find_child("FrontDoor", true, false)
		player.teleport(door.global_position + door.global_basis.z * 2.4 + Vector3(1.2, 0.05, 0))
	(cam as IsoCamera).snap_to_target()
	face_camera(player)
	for shot: Array in shots:
		clock.set_time(shot[0] / 60, shot[0] % 60)
		await settle(20)
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		world.get_texture().get_image().save_png("%s/%s%s.png" % [out_dir, shot[1], "_close" if close else ""])
		print("shot ", shot[1])
