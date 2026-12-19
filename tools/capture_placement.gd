extends "res://tools/capture/capture_base.gd"
## Captures the entity placer in action for review: the Imp holds a test cube
## with his powers, swings it about in front of him (turning to follow), sets
## it down, then puts a second beside it. Run (not headless) with
## --fixed-fps 30 -s res://tools/capture_placement.gd -- <out dir>; writes
## frame_0000.png... at the game's own low resolution, through the game camera,
## with cursor look and camera drift off.


func run() -> void:
	var placer: EntityPlacer = main.find_child("EntityPlacer", true, false)
	placer.follow_mouse = false
	menu.teleport(Vector2i(27, 21))
	for i in 20: await process_frame

	await shoot(12)
	placer.begin("test_cube")
	await shoot(20)
	# Swing it about in front of him (below him on screen, so he faces us).
	var at := on_frame(player.global_position)
	for offset in [Vector2(70, 40), Vector2(20, 60), Vector2(-60, 45), Vector2(-25, 70), Vector2(35, 55)]:
		placer.aim_at_screen(cam, at + offset)
		await shoot(18)
	await shoot(16)
	placer.confirm()
	await shoot(24)
	placer.begin("test_cube")
	await shoot(10)
	var first: Vector3 = (get_first_node_in_group("world_grid") as WorldGrid).objects.body(placer.placed_ids()[0]).global_position
	placer.aim_at_world(first + Vector3(-0.4, 0.4, 0.0), Vector3.LEFT)
	await shoot(26)
	placer.confirm()
	await shoot(30)
