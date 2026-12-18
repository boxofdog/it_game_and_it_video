extends SceneTree
## Grabs the real screen (not the game's internal picture) after the game has
## settled, for the live check. Run under a display at the size to check:
##   godot --path . --resolution 2560x1440 -s res://tools/capture/screen_grab.gd -- <out.png>
## Needs ImageMagick's `import` (an X display). Prints the pixel size in use.


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if not args.is_empty() else "/tmp/screen.png"
	var main: PixelDisplay = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i in 10: await process_frame
	(main.find_child("DebugMenu", true, false) as DebugMenu).set_cursor_look(false)
	for i in 100: await process_frame
	OS.execute("import", ["-window", "root", out])
	print("pixel size %d, grabbed %s" % [main.pixel_scale, out])
	quit()
