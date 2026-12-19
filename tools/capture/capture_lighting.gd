extends "res://tools/capture/capture_base.gd"
## One still per lighting preset (data/lighting/*.tres) from the game camera
## in front of the range house: <out>/<preset>.png. Run with --rendering-driver vulkan to see the
## mist and haze (Forward+ only). Optional second argument: presets to shoot,
## comma separated. Third argument `close`: zoomed in on the Imp beside the
## villager instead (<preset>_close.png), to judge the characters' shading and
## shadows.

func run() -> void:
	var rig: LightingRig = get_first_node_in_group(LightingRig.GROUP)
	var names := []
	var args := OS.get_cmdline_user_args()
	if args.size() > 1:
		names = args[1].split(",")
	else:
		for f in DirAccess.get_files_at("res://data/lighting"):
			if f.ends_with(".tres"):
				names.append(f.get_basename())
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
	for n: String in names:
		rig.apply(load("res://data/lighting/%s.tres" % n))
		await settle(20)
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		world.get_texture().get_image().save_png("%s/%s%s.png" % [out_dir, n, "_close" if close else ""])
		print("shot ", n)
