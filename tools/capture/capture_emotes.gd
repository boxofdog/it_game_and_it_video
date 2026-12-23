extends "res://tools/capture/capture_base.gd"
## The emote picker, the whole screen (UI included): on mouse and keyboard
## the drum comes up, the wheel turns it two rows and letting go pulls that
## face; then on a gamepad the radial comes up, the stick sweeps round to the
## top and springs back, and he claps. Real speed, <out>/frame_*.png at 30 fps, plus
## stills <out>/drum.png, <out>/radial.png and, for the look of the same
## picker with fewer slices, the abilities' <out>/ability_radial.png.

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
	await screen(60)
	modes.set_pad(true)
	press(&"emote", true)
	await screen(10)
	for aim in [&"look_right", &"look_back", &"look_left"]:
		Input.action_press(aim)
		await screen(6)
		Input.action_release(aim)
	Input.action_press(&"look_forward")
	await screen(12)
	await still("radial")
	Input.action_release(&"look_forward")
	press(&"emote", false)
	await screen(80)
	press(&"ability", true)
	Input.action_press(&"look_left")
	await settle(12)
	await still("ability_radial")
	Input.action_release(&"look_left")
