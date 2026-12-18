extends SceneTree
## Captures a villager being shooed off a building site for review: from the
## map overlook, the test pond's ghost goes over a villager (red), a click
## makes it jump, startled, and scurry off; the ghost turns purple and the
## next click places the pond. Run (not headless) with --fixed-fps 30
## -s res://tools/capture_shoo.gd -- <out dir>; writes frame_0000.png... at
## the game's own low resolution, through the game camera, with cursor look
## and camera drift off.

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
	var villager: CharacterMotor = main.find_child("TestVillager", true, false)
	var brain: VillagerBrain = villager.get_node("Brain")
	for i in 10: await physics_frame
	placer.follow_mouse = false
	menu.set_cursor_look(false)
	menu.set_camera_drift(false)
	menu.teleport(Vector2i(27, 21))
	# The villager has wandered onto open ground a few tiles from the Imp.
	brain.set_mode(VillagerBrain.Mode.MOTIONLESS)
	var spot := Vector2i(-1, -1)
	for r in range(3, 10):
		for x in range(-r, r + 1):
			for z in range(-r, r + 1):
				var c := Vector2i(27, 24) + Vector2i(x, z)
				if spot.x < 0 and grid.objects.can_place(grid, "test_pond", c - Vector2i(1, 0), 0) \
						and grid.objects.can_place(grid, "test_pond", c - Vector2i(1, 3), 0) \
						and grid.objects.can_place(grid, "test_pond", c + Vector2i(2, 0), 0):
					spot = c
	brain.home = grid.cell_to_world(spot)
	brain.go_home()
	for i in 20: await process_frame
	var cam := player.get_viewport().get_camera_3d() as IsoCamera

	await _shoot(10)
	placer.begin("test_pond")
	await _shoot(40)  # flying up
	# Slide the ghost across onto the villager.
	var site := spot - Vector2i(1, 0)
	for step in [Vector2i(-4, 2), Vector2i(-2, 1), Vector2i(0, 0)]:
		placer.aim_at_world(grid.cell_to_world(site + step))
		await _shoot(14)
	await _shoot(16)  # red: someone's in the way
	placer.confirm()  # shoo!
	await _shoot(50)
	placer.confirm()
	brain.set_mode(VillagerBrain.Mode.TESTING)
	await _shoot(80)
	quit()


func _shoot(frames: int) -> void:
	for i in frames:
		await process_frame
		await RenderingServer.frame_post_draw
		_world.get_texture().get_image().save_png("%s/frame_%04d.png" % [_out, _frame])
		_frame += 1
