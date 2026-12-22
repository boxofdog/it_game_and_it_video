extends "res://tools/capture/capture_base.gd"
## The ability picker, the whole screen (UI included), a villager on the
## Imp's left on screen: on mouse and keyboard the drum comes up on
## Subjugate and letting go subjugates the villager; on a gamepad the radial comes up, the
## stick leans left to Cleanse and letting go cleanses it; back on the drum
## (opening on Cleanse), a turn up to Place block picks up a block to place. Real speed,
## <out>/frame_*.png at 30 fps, plus stills <out>/drum.png, <out>/radial.png
## and <out>/place.png.

var picker: AbilityPicker
var modes: Node


func _init() -> void:
	time_limit = 1500.0  # software rendering: the subjugation and cleanse run long


func run() -> void:
	root.get_node("GameState").clock.set_time(14, 0)
	player.get_node("Controller").process_mode = Node.PROCESS_MODE_INHERIT
	player.get_node("IdleFidgets").process_mode = Node.PROCESS_MODE_DISABLED
	picker = main.find_child("AbilityPicker", true, false)
	modes = root.get_node("InputMode")
	var brain: VillagerBrain = get_first_node_in_group(&"villager_brain")
	brain.set_mode(VillagerBrain.Mode.MOTIONLESS)
	var villager := brain.get_parent() as CharacterMotor
	face_camera(player)
	# Screen left: the drum comes up on his right.
	var left := (cam.global_position - player.global_position).slide(Vector3.UP).normalized().cross(Vector3.UP)
	villager.teleport(player.global_position + left * 1.6)
	villager.facing_yaw = atan2(left.x, left.z)  # facing the Imp
	await settle(30)
	# The cursor on the villager: he looks its way (xvfb's sits up top).
	Input.warp_mouse(main.world_to_ui(villager.global_position + Vector3.UP * 0.5) * main.ui.scale)
	modes.set_pad(false)
	await _screen(8)
	_ability(true)
	await _screen(10)
	_wheel(MOUSE_BUTTON_WHEEL_DOWN)
	await _screen(8)
	_wheel(MOUSE_BUTTON_WHEEL_UP)
	await _screen(8)
	await _still("drum")
	_ability(false)
	await _screen(10)
	await _screen_while(brain.is_being_subjugated, 600)
	await _screen(30)
	modes.set_pad(true)
	_ability(true)
	await _screen(12)
	Input.action_press(&"look_left")
	await _screen(8)
	Input.action_release(&"look_left")
	await _screen(6)
	await _still("radial")
	_ability(false)
	await _screen(10)
	await _screen_while(brain.is_being_cleansed, 900)
	await _screen(20)
	modes.set_pad(false)
	# The ghost stays on the tile in front of him (xvfb's cursor sits up top).
	(get_first_node_in_group(&"entity_placer") as EntityPlacer).follow_mouse = false
	_ability(true)
	await _screen(10)
	_wheel(MOUSE_BUTTON_WHEEL_UP)  # it opens on the last one done: Cleanse
	await _screen(10)
	_ability(false)
	await _screen(50)
	await _still("place")
	(get_first_node_in_group(&"entity_placer") as EntityPlacer).cancel()
	await _screen(20)


## The ability button, as a real press (seen on the next frame).
func _ability(down: bool) -> void:
	var e := InputEventAction.new()
	e.action = &"ability"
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


## Frames of the whole screen while `going` holds (at most `cap` frames).
func _screen_while(going: Callable, cap: int) -> void:
	for i in cap / 2:
		if not going.call():
			return
		await _screen(2)


func _still(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out_dir, name])
