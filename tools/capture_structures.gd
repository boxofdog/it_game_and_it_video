extends SceneTree
## Captures structure placement for review: the view flies up into the map
## overlook (the Imp hidden), the test pond's ghost moves about through the
## ground (red over somewhere it can't go), the view tilts and springs back,
## pans, the pond is set down and fills, and the view flies back down. Run
## (not headless) with --fixed-fps 30 -s res://tools/capture_structures.gd
## -- <out dir>; writes frame_0000.png... at the game's own low resolution,
## through the game camera, with cursor look and camera drift off.

var _out := "user://capture"
var _world: SubViewport
var _frame := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_world = main.find_child("World", true, false)
	var menu: DebugMenu = main.find_child("DebugMenu", true, false)
	var placer: EntityPlacer = main.find_child("EntityPlacer", true, false)
	var player: CharacterMotor = main.find_child("Player", true, false)
	var grid: WorldGrid = main.find_child("WorldGrid", true, false)
	for i in 10: await physics_frame
	placer.follow_mouse = false
	menu.set_cursor_look(false)
	menu.set_camera_drift(false)
	menu.teleport(Vector2i(27, 21))
	for i in 20: await process_frame
	var cam := player.get_viewport().get_camera_3d() as IsoCamera

	await _shoot(15)
	placer.begin("test_pond")
	await _shoot(30)  # flying up
	# The ghost wanders over the map (through the screen, like the cursor).
	var middle := Vector2(_world.size) * 0.5
	for offset in [Vector2(-90, 20), Vector2(-40, 60), Vector2(60, 50), Vector2(110, -10), Vector2(30, -60)]:
		placer.aim_at_screen(cam, middle + offset)
		await _shoot(14)
	# Somewhere it can't go: over a tree, or failing that the reserved spawn.
	var bad := Vector2i(27, 21)
	for x in grid.width:
		for z in grid.depth:
			var c := Vector2i(x, z)
			if grid.has_tree(c) and grid.cell_to_world(c).distance_to(cam.overlook_focus) < 6.0:
				bad = c
	placer.aim_at_world(grid.cell_to_world(bad))
	await _shoot(22)
	# Tilt flatter, let go (springs back), then steeper.
	placer.aim_at_screen(cam, middle + Vector2(-50, 40))
	Input.action_press("camera_tilt_up")
	await _shoot(16)
	Input.action_release("camera_tilt_up")
	await _shoot(24)
	Input.action_press("camera_tilt_down")
	await _shoot(12)
	Input.action_release("camera_tilt_down")
	await _shoot(24)
	# Pan across a little.
	Input.action_press("move_left")
	await _shoot(20)
	Input.action_release("move_left")
	await _shoot(6)
	placer.aim_at_screen(cam, middle + Vector2(10, 30))
	await _shoot(10)
	# Set it down on open ground near the Imp (so it's in view once the view
	# is back down with him), a little below him on screen.
	var spot := grid.world_to_cell(player.global_position + Basis(Vector3.UP, deg_to_rad(cam.yaw_degrees)) * Vector3(-1.5, 0.0, 3.0))
	for r in 8:
		for x in range(-r, r + 1):
			for z in range(-r, r + 1):
				placer.aim_at_world(grid.cell_to_world(spot + Vector2i(x, z)))
				if placer.valid:
					break
			if placer.valid:
				break
		if placer.valid:
			break
	await _shoot(16)
	placer.confirm()
	await _shoot(90)  # fills, and the view flies back down
	quit()


func _shoot(frames: int) -> void:
	for i in frames:
		await process_frame
		await RenderingServer.frame_post_draw
		_world.get_texture().get_image().save_png("%s/frame_%04d.png" % [_out, _frame])
		_frame += 1
