extends "res://tools/capture/capture_base.gd"
## The emote picker, the whole screen (UI included): on mouse and keyboard
## the drum comes up, the wheel turns it two rows and letting go claps; then
## on a gamepad the radial comes up, the stick sweeps round to the top and
## letting go waves. Real speed, <out>/frame_*.png at 30 fps, plus stills
## <out>/drum.png and <out>/radial.png.

var picker: EmotePicker
var modes: Node


func run() -> void:
	root.get_node("GameState").clock.set_time(14, 0)
	player.get_node("Controller").process_mode = Node.PROCESS_MODE_INHERIT
	picker = main.find_child("EmotePicker", true, false)
	modes = root.get_node("InputMode")
	face_camera(player)
	await settle(30)
	modes.set_pad(false)
	await _screen(8)
	_emote(true)
	await _screen(10)
	for i in 2:
		_wheel(MOUSE_BUTTON_WHEEL_DOWN)
		await _screen(8)
	await _still("drum")
	_emote(false)
	await _screen(80)
	modes.set_pad(true)
	_emote(true)
	await _screen(10)
	for aim in [&"look_right", &"look_back", &"look_left", &"look_forward"]:
		Input.action_press(aim)
		await _screen(6)
		Input.action_release(aim)
	await _screen(6)
	await _still("radial")
	_emote(false)
	await _screen(100)


## The emote button, as a real press (seen on the next frame).
func _emote(down: bool) -> void:
	var e := InputEventAction.new()
	e.action = &"emote"
	e.pressed = down
	Input.parse_input_event(e)


func _wheel(button: MouseButton) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = down
		Input.parse_input_event(e)


## The next `frames` frames of the whole screen, every other one (30 fps).
func _screen(frames: int) -> void:
	for i in frames:
		await process_frame
		await RenderingServer.frame_post_draw
		if i % 2 == 0:
			root.get_texture().get_image().save_png("%s/frame_%04d.png" % [out_dir, frame])
			frame += 1


func _still(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])
