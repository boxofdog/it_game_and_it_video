extends SceneTree
## Captures the entity placer in action for review: the Imp holds a test cube
## with his powers, swings it about in front of him (turning to follow), sets
## it down, then puts a second beside it. Run (not headless) with
## --fixed-fps 30 -s res://tools/capture_placement.gd -- <out dir>; writes
## frame_0000.png... at the game's own low resolution, through the game camera,
## with cursor look and camera drift off.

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
	for i in 10: await physics_frame
	placer.follow_mouse = false
	menu.set_cursor_look(false)
	menu.set_camera_drift(false)
	menu.teleport(Vector2i(27, 21))
	for i in 20: await process_frame

	await _shoot(12)
	placer.begin("test_cube")
	await _shoot(20)
	# Swing it about in front of him (below him on screen, so he faces us).
	var cam := player.get_viewport().get_camera_3d()
	var at := cam.unproject_position(player.global_position)
	for offset in [Vector2(70, 40), Vector2(20, 60), Vector2(-60, 45), Vector2(-25, 70), Vector2(35, 55)]:
		placer.aim_at_screen(cam, at + offset)
		await _shoot(18)
	await _shoot(16)
	placer.confirm()
	await _shoot(24)
	placer.begin("test_cube")
	await _shoot(10)
	var first: Vector3 = (player.get_tree().get_first_node_in_group("world_grid") as WorldGrid).objects.body(placer.placed_ids()[0]).global_position
	placer.aim_at_world(first + Vector3(-0.4, 0.4, 0.0), Vector3.LEFT)
	await _shoot(26)
	placer.confirm()
	await _shoot(30)
	quit()


func _shoot(frames: int) -> void:
	for i in frames:
		await process_frame
		await RenderingServer.frame_post_draw
		_world.get_texture().get_image().save_png("%s/frame_%04d.png" % [_out, _frame])
		_frame += 1
