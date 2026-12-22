extends "res://tools/capture/capture_base.gd"
## The emote picker, the whole screen (UI included): on mouse and keyboard
## the drum comes up, the wheel turns it two rows and letting go claps; then
## on a gamepad the radial comes up, the stick sweeps round to the top and
## letting go waves. Real speed, <out>/frame_*.png at 30 fps, plus stills
## <out>/drum.png and <out>/radial.png.

var modes: Node


func run() -> void:
	root.get_node("GameState").clock.set_time(14, 0)
	player.get_node("Controller").process_mode = Node.PROCESS_MODE_INHERIT
	modes = root.get_node("InputMode")
	face_camera(player)
	await settle(30)
	modes.set_pad(false)
	await screen(8)
	press(&"emote", true)
	await screen(10)
	for i in 2:
		wheel(MOUSE_BUTTON_WHEEL_DOWN)
		await screen(10)
	await still("drum")
	press(&"emote", false)
	await screen(80)
	modes.set_pad(true)
	press(&"emote", true)
	await screen(10)
	for aim in [&"look_right", &"look_back", &"look_left", &"look_forward"]:
		Input.action_press(aim)
		await screen(6)
		Input.action_release(aim)
	await screen(6)
	await still("radial")
	press(&"emote", false)
	await screen(100)
