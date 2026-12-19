extends "res://tools/capture/capture_base.gd"
## Ground mist parting round the Imp: he walks a loop through it at night
## (the world clock set to MIST_TIME), the camera following, then stands
## while the trail fills back in. <out>/frame_*.png, 30 fps, real speed.
## Needs --rendering-driver vulkan for the true Forward+ look.

const MIST_TIME := "23:00"

func run() -> void:
	var at := DayCycle.minute_of(MIST_TIME)
	root.get_node("GameState").clock.set_time(at / 60, at % 60)
	player.get_node("Controller").process_mode = Node.PROCESS_MODE_DISABLED
	still_villager()
	var door: Node3D = main.find_child("FrontDoor", true, false)
	player.teleport(door.global_position + door.global_basis.z * 3.0 + Vector3(3.0, 0.05, 0))
	(cam as IsoCamera).snap_to_target()
	await settle(60)
	for leg in [[Vector3(-1, 0, 0), 70], [Vector3(0, 0, 1), 50], [Vector3(1, 0, 0), 70], [Vector3(0, 0, -1), 50], [Vector3.ZERO, 120]]:
		await _walk(leg[0], leg[1])


func _walk(dir: Vector3, frames: int) -> void:
	for i in frames:
		player.move_direction = dir
		await process_frame
		await RenderingServer.frame_post_draw
		if i % 2 == 0:
			world.get_texture().get_image().save_png("%s/frame_%04d.png" % [out_dir, frame])
			frame += 1
	player.move_direction = Vector3.ZERO
