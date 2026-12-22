extends "res://tools/capture/capture_base.gd"
## The ability picker, the whole screen (UI included), a villager on the
## Imp's left on screen, as clips at 30 fps, real speed:
##
## - <out>/subjugate: he faces the camera; the drum comes up on Subjugate and
##   letting go does it. He turns to the villager as he sets about it.
##   Plus a still, drum.png.
## - <out>/cleanse: he steps off to the right, his back half to it; the
##   radial comes up, the stick leans left to Cleanse and letting go does
##   it. He turns round on the spot to face it. Plus a still, radial.png.


func run() -> void:
	root.get_node("GameState").clock.set_time(14, 0)
	player.get_node("Controller").process_mode = Node.PROCESS_MODE_INHERIT
	var modes := root.get_node("InputMode")
	var brain: VillagerBrain = get_first_node_in_group(&"villager_brain")
	brain.set_mode(VillagerBrain.Mode.MOTIONLESS)
	var villager := brain.get_parent() as CharacterMotor
	face_camera(player)
	# Screen left: the drum comes up on his right.
	var left := (cam.global_position - player.global_position).slide(Vector3.UP).normalized().cross(Vector3.UP)
	villager.teleport(player.global_position + left * 1.6)
	villager.facing_yaw = atan2(left.x, left.z)  # facing the Imp
	await settle(30)

	into("subjugate")
	modes.set_pad(false)
	await screen(8)
	press(&"ability", true)
	await screen(10)
	wheel(MOUSE_BUTTON_WHEEL_DOWN)
	await screen(10)
	wheel(MOUSE_BUTTON_WHEEL_UP)
	await screen(12)
	await still("drum")
	press(&"ability", false)
	await screen(150)
	await skip_while(brain.is_being_subjugated)

	into("cleanse")
	Input.action_press(&"move_right")
	await screen(20)
	Input.action_release(&"move_right")
	await screen(16)
	modes.set_pad(true)
	press(&"ability", true)
	await screen(12)
	Input.action_press(&"look_left")
	await screen(8)
	Input.action_release(&"look_left")
	await screen(6)
	await still("radial")
	press(&"ability", false)
	await screen(130)
