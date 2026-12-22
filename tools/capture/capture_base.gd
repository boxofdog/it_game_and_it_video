extends SceneTree
## Shared groundwork for capture scripts (the gameplay-capture skill). A
## capture extends this file, overrides `run()` and calls `shoot()`:
##
##   extends "res://tools/capture/capture_base.gd"
##   func run() -> void:
##       face_camera(player)
##       await shoot(60)
##
## Run it (not headless) at the configured viewport size:
##   godot --path . --fixed-fps 60 --resolution 1920x1080 -s res://tools/capture/<script>.gd -- <out dir>
## It writes frame_0000.png... at the game's own resolution, straight from the
## game camera's picture (the screen shows each of these pixels as an even
## block), with cursor look, camera drift and idle fidgets off so the clip is
## the same every run. Turn the result into a GIF or contact sheet with
## tools/capture/encode.sh.

var out_dir := "user://capture"
var _base_dir := "user://capture"
var main: PixelDisplay
var world: SubViewport
var menu: DebugMenu
var player: CharacterMotor
var cam: Camera3D
var frame := 0
## Seconds before giving up: a script error mid-capture would otherwise leave
## the game running with nothing to quit it.
var time_limit := 600.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out_dir = args[0]
	_base_dir = out_dir
	DirAccess.make_dir_recursive_absolute(out_dir)
	create_timer(time_limit, true, false, true).timeout.connect(func() -> void:
		push_error("capture timed out after %d s" % time_limit)
		quit(1))
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i in 10: await physics_frame  # the scene readies on the first frames
	world = main.world
	menu = main.find_child("DebugMenu", true, false)
	player = main.find_child("Player", true, false)
	cam = world.get_camera_3d()
	menu.set_cursor_look(false)
	menu.set_camera_drift(false)
	player.get_node("IdleFidgets").process_mode = Node.PROCESS_MODE_DISABLED
	for i in 20: await physics_frame
	await run()
	print("captured %d frames to %s" % [frame, ProjectSettings.globalize_path(out_dir)])
	quit()


## Switch output to a subdirectory of the base capture directory ("" resets to base).
func into(sub := "") -> void:
	out_dir = _base_dir if sub.is_empty() else "%s/%s" % [_base_dir, sub]
	DirAccess.make_dir_recursive_absolute(out_dir)
	frame = 0


## Override: set the scene up and call shoot().
func run() -> void:
	await shoot(30)


## Save the next `frames` frames (every `every`-th one).
func shoot(frames: int, every := 1) -> void:
	for i in frames:
		await process_frame
		await RenderingServer.frame_post_draw
		if i % every == 0:
			world.get_texture().get_image().save_png("%s/frame_%04d.png" % [out_dir, frame])
			frame += 1


## Turn a character to face the camera (only the visual turns; see CharacterMotor).
func face_camera(who: CharacterMotor) -> void:
	var toward := cam.global_basis.z
	who.facing_yaw = atan2(-toward.x, -toward.z)


## The test villager, held still for a clip (its brain off), or null.
func still_villager() -> CharacterMotor:
	var brain: VillagerBrain = get_first_node_in_group(&"villager_brain")
	if brain == null:
		return null
	brain.set_mode(VillagerBrain.Mode.STATIC)
	brain.process_mode = Node.PROCESS_MODE_DISABLED
	return brain.get_parent() as CharacterMotor


## Where a world point lands in the saved frames (game pixels), for cropping.
func on_frame(point: Vector3) -> Vector2:
	return cam.unproject_position(point)


## An encode.sh crop (WxH+X+Y, game pixels) of `size` centred on the middle of
## `points` (world positions), printed and returned.
func crop_around(points: Array, size: Vector2i) -> String:
	var middle := Vector2.ZERO
	for p: Vector3 in points:
		middle += on_frame(p)
	middle /= maxf(1.0, points.size())
	var crop := "%dx%d+%d+%d" % [size.x, size.y, int(middle.x) - size.x / 2, int(middle.y) - size.y / 2]
	print("crop ", crop)
	return crop


## The next `frames` frames of the whole screen (UI included), every other one
## (30 fps). The ones between aren't drawn: software rendering is the slow part.
func screen(frames: int) -> void:
	for i in frames:
		await process_frame
		RenderingServer.render_loop_enabled = i % 2 == 0
		if i % 2 == 0:
			await still("frame_%04d" % frame)
			frame += 1
	RenderingServer.render_loop_enabled = true


## The whole screen as it's drawn this frame, to <out>/`name`.png.
func still(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])


## Let frames pass undrawn while `going` holds.
func skip_while(going: Callable) -> void:
	RenderingServer.render_loop_enabled = false
	while going.call():
		await process_frame
	RenderingServer.render_loop_enabled = true


## `action` pressed or let go as a real event (seen on the next frame).
func press(action: StringName, down: bool) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = down
	Input.parse_input_event(e)


## One notch of the scroll wheel.
func wheel(button: MouseButton) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = down
		Input.parse_input_event(e)


## Let `frames` physics frames pass without saving (to settle after a setup).
func settle(frames := 60) -> void:
	for i in frames:
		await physics_frame
