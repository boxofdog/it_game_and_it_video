extends SceneTree
## Run with --headless --fixed-fps 60 -s res://tests/test_pixel_scale.gd.
## The pixel size follows the screen: whatever the window, the game picture
## stays about 480 rows in whole-number pixels (1440p 3x: 853x480, 1080p 2x,
## 4K 5x), each game pixel a whole number of screen pixels; the UI scales
## with the screen (laid out for 1080p); the mouse still lands where it
## points; and the debug menu's chunky pixels and vsync reach it.

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	var main: Control = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i in 10: await physics_frame
	var view: SubViewport = main.world
	var cam := view.get_camera_3d() as Camera3D
	var menu: DebugMenu = main.find_child("DebugMenu", true, false)

	print("Picture size by screen")
	for screen in [[Vector2i(1280, 720), 2], [Vector2i(1920, 1080), 2], [Vector2i(2560, 1440), 3], [Vector2i(3440, 1440), 3], [Vector2i(3840, 2160), 5], [Vector2i(1920, 1200), 3], [Vector2i(2560, 1600), 3]]:
		var size: Vector2i = screen[0]
		root.size = size
		for i in 4: await process_frame
		var ui: float = main.ui_to_screen()
		var rows := view.size.y - 2  # one spare pixel above and below for the camera's sub-pixel slide
		var on_screen: float = main.game_view.scale.y  # screen pixels per game pixel
		var covers: bool = (view.size.y - 1) * on_screen >= size.y and (view.size.x - 1) * on_screen >= size.x
		check(main.pixel_scale == screen[1] and is_equal_approx(on_screen, main.pixel_scale) and covers and absi(rows - 480) <= 120,
				"%d x %d: %dx pixels (whole screen pixels, covering it), a %d x %d picture" % [size.x, size.y, main.pixel_scale, view.size.x - 2, rows])
		var scaled: Control = main.ui
		check(is_equal_approx(ui, minf(size.x / 1920.0, size.y / 1080.0)) and scaled.scale.is_equal_approx(Vector2.ONE * ui) and (scaled.size * ui).is_equal_approx(Vector2(size)),
				"  the UI scales with it, filling the screen (%.2fx)" % ui)
	root.size = Vector2i(2560, 1440)
	for i in 4: await process_frame
	var move := InputEventMouseMotion.new()
	move.position = Vector2(1280, 720)  # the middle of the screen, in window pixels
	move.global_position = move.position
	move.relative = Vector2(3, 0)
	Input.parse_input_event(move)
	for i in 3: await process_frame
	var aimed := view.get_mouse_position()
	var middle := Vector2(view.size) * 0.5
	check(aimed.distance_to(middle) < 2.0, "the mouse in the middle of the screen is the middle of the picture (%s of %s)" % [aimed, Vector2(view.size)])
	var world_height := cam.size
	check(view.size.x - 2 == 854 and view.size.y - 2 == 480, "1440p is the 853 x 480 picture (%d x %d; the half pixel rounds up)" % [view.size.x - 2, view.size.y - 2])
	menu.set_chunky_pixels(true)
	for i in 4: await process_frame
	check(main.pixel_scale == 4 and view.size.y - 2 == 360, "chunky pixels: 4x at 1440p, 360 rows (%dx)" % main.pixel_scale)
	check(is_equal_approx(cam.size, world_height), "the camera shows the same patch of world either way")
	menu.set_chunky_pixels(false)
	for i in 4: await process_frame
	check(main.pixel_scale == 3, "and back to 3x")
	main.fixed_pixel_scale = 2
	for i in 4: await process_frame
	check(main.pixel_scale == 2, "a fixed pixel size overrides the pick (captures)")
	main.fixed_pixel_scale = 0
	menu.set_vsync(false)
	check(DisplayServer.get_name() == "headless" or DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED, "vsync toggles off")
	menu.set_vsync(true)
	menu.set_info(true)
	for i in 4: await process_frame
	var info: String = (menu.find_child("Info", true, false) as Label).text
	check(info.contains("fps (") and info.contains("picture 854 x 480 at 3x on 2560 x 1440"), "the readout shows frame time and the picture (%s)" % info.get_slice("\n", 1))
	check(PixelDisplay.scale_for(1440, 480) == 3 and PixelDisplay.scale_for(100, 480) == 1, "the pick never drops below 1x")

	print("pixel scale: %s" % ("PASS" if failures == 0 else "FAIL (%d)" % failures))
	quit(1 if failures else 0)
