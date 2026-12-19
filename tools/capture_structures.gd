extends "res://tools/capture/capture_base.gd"
## Captures structure placement for review: the view flies up into the map
## overlook (the Imp hidden), the test pond's ghost moves about through the
## ground (red over somewhere it can't go), the view tilts and springs back,
## pans, the pond is set down and fills, and the view flies back down. Run
## (not headless) with --fixed-fps 30 -s res://tools/capture_structures.gd
## -- <out dir>; writes frame_0000.png... at the game's own low resolution,
## through the game camera, with cursor look and camera drift off.


func _aim_open_spot(placer: EntityPlacer, grid: WorldGrid, spot: Vector2i) -> void:
	for r in 8:
		for x in range(-r, r + 1):
			for z in range(-r, r + 1):
				placer.aim_at_world(grid.cell_to_world(spot + Vector2i(x, z)))
				if placer.valid:
					return


func run() -> void:
	var placer: EntityPlacer = main.find_child("EntityPlacer", true, false)
	var grid: WorldGrid = main.find_child("WorldGrid", true, false)
	placer.follow_mouse = false
	menu.teleport(Vector2i(27, 21))
	for i in 20: await process_frame
	var iso := cam as IsoCamera

	await shoot(15)
	placer.begin("test_pond")
	await shoot(30)  # flying up
	# The ghost wanders over the map (through the screen, like the cursor).
	var middle := Vector2(world.size) * 0.5
	for offset in [Vector2(-90, 20), Vector2(-40, 60), Vector2(60, 50), Vector2(110, -10), Vector2(30, -60)]:
		placer.aim_at_screen(iso, middle + offset)
		await shoot(14)
	# Somewhere it can't go: over a tree, or failing that the reserved spawn.
	var bad := Vector2i(27, 21)
	for x in grid.width:
		for z in grid.depth:
			var c := Vector2i(x, z)
			if grid.has_tree(c) and grid.cell_to_world(c).distance_to(iso.overlook_focus) < 6.0:
				bad = c
	placer.aim_at_world(grid.cell_to_world(bad))
	await shoot(22)
	# Tilt flatter, let go (springs back), then steeper.
	placer.aim_at_screen(iso, middle + Vector2(-50, 40))
	Input.action_press("camera_tilt_up")
	await shoot(16)
	Input.action_release("camera_tilt_up")
	await shoot(24)
	Input.action_press("camera_tilt_down")
	await shoot(12)
	Input.action_release("camera_tilt_down")
	await shoot(24)
	# Pan across a little.
	Input.action_press("move_left")
	await shoot(20)
	Input.action_release("move_left")
	await shoot(6)
	placer.aim_at_screen(iso, middle + Vector2(10, 30))
	await shoot(10)
	# Set it down on open ground near the Imp (so it's in view once the view
	# is back down with him), a little below him on screen.
	var spot := grid.world_to_cell(player.global_position + Basis(Vector3.UP, deg_to_rad(iso.yaw_degrees)) * Vector3(-1.5, 0.0, 3.0))
	_aim_open_spot(placer, grid, spot)
	await shoot(16)
	placer.confirm()
	await shoot(90)  # fills, and the view flies back down
