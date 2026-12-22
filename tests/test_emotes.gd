extends SceneTree
## Run with --headless --fixed-fps 60 -s res://tests/test_emotes.gd.
## The emote picker: the controls in use (InputMode) follow whichever was
## touched last. D-pad up on a gamepad brings up the radial (the right stick
## picks a slice); B or the scroll wheel's click on mouse and keyboard the
## drum (the arrows or the wheel turn it, round and round). He stands still
## and his gaze lets go of the stick meanwhile. Held, letting go does the
## pick; tapped, it stays up till pressed again. The pick is a clap or
## a face, held a while. With nothing picked, or cancelled, nothing
## happens.

var failures := 0
var player: CharacterMotor
var picker: EmotePicker
var controller: Node


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i in 10: await physics_frame
	player = main.find_child("Player", true, false)
	controller = player.get_node("Controller")
	player.get_node("IdleFidgets").process_mode = Node.PROCESS_MODE_DISABLED
	picker = main.find_child("EmotePicker", true, false) as EmotePicker
	check(picker != null, "the UI has an emote picker")
	if picker == null:
		_finish()
		return
	var modes := root.get_node("InputMode")
	var visual := player.visual as GlbCharacterVisual

	print("Which controls")
	await _send(_pad_button(JOY_BUTTON_A))
	check(modes.pad, "pressing a pad button: on the pad")
	await _send(_key(KEY_W))
	check(not modes.pad, "pressing a key: on mouse and keyboard")
	var stick := InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_RIGHT_X
	stick.axis_value = 0.1
	await _send(stick)
	check(not modes.pad, "a resting stick's drift doesn't count")
	stick.axis_value = 0.9
	await _send(stick)
	check(modes.pad, "leaning it does")
	stick.axis_value = 0.0
	await _send(stick)
	var nudge := InputEventMouseMotion.new()
	nudge.relative = Vector2(20, 0)
	await _send(nudge)
	check(not modes.pad, "moving the mouse goes back to mouse and keyboard")

	print("Drum (mouse and keyboard)")
	var b_key := _key(KEY_B)
	await _press(b_key)
	check(picker.is_open() and picker.style == WheelPicker.Style.DRUM, "holding B brings up the drum")
	var first := picker.selected
	check(first >= 0, "with a pick in the middle straight away (%d)" % first)
	await _send(_wheel(MOUSE_BUTTON_WHEEL_DOWN))
	await _send(_wheel(MOUSE_BUTTON_WHEEL_DOWN))
	check(picker.selected == posmod(first + 2, Emotes.count()), "the scroll wheel turns it down a row a notch (%d)" % picker.selected)
	for i in 3:
		await _send(_wheel(MOUSE_BUTTON_WHEEL_UP))
	check(picker.selected == posmod(first - 1, Emotes.count()), "and back up, round past the top to the bottom (%d)" % picker.selected)
	var down := _key(KEY_DOWN)
	var from := player.global_position
	await _press(down)
	for i in 20: await physics_frame
	check(picker.selected == first and player.move_direction == Vector3.ZERO and player.global_position.distance_to(from) < 0.01,
		"the down arrow turns it too, and doesn't walk him (%d)" % picker.selected)
	await _release(down)
	await _send(_key(KEY_UP))
	check(picker.selected == posmod(first - 1, Emotes.count()), "and the up arrow back")
	var clap := Emotes.index_of(&"clap")
	picker.turn(clap - picker.selected)
	var picked := [&""]
	picker.chosen.connect(func(id: StringName) -> void: picked[0] = id)
	await _release(b_key)
	check(not picker.is_open() and picked[0] == &"clap" and not controller.picking, "letting go of B does the pick: clap")
	var clapped := 0.0
	for i in 30:
		await process_frame
		clapped = maxf(clapped, visual.clap_smack())
	check(clapped > 0.5, "and he claps (%.2f)" % clapped)
	picked[0] = &""
	await _send(b_key)
	for i in 30: await process_frame
	check(picker.is_open() and picker.selected == clap, "a tap of B brings it up, on the last one done, and it stays")
	await _send(down)
	await _send(b_key)
	check(not picker.is_open() and picked[0] == Emotes.id_of(clap + 1), "pressing B again does the pick (%s)" % picked[0])
	var middle := InputEventMouseButton.new()
	middle.button_index = MOUSE_BUTTON_MIDDLE
	await _press(middle)
	check(picker.is_open(), "pressing the scroll wheel brings it up")
	await _send(_wheel(MOUSE_BUTTON_WHEEL_DOWN))
	picked[0] = &""
	await _release(middle)
	check(not picker.is_open() and picked[0] == Emotes.id_of(clap + 2), "scrolling and letting go does the pick (%s)" % picked[0])
	await _send(middle)
	check(picker.is_open(), "a click of the wheel brings it up and it stays")
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	picked[0] = &""
	await _send(right)
	check(not picker.is_open() and picked[0] == &"" and not controller.picking, "a right click puts it away, doing nothing")
	for i in 180: await physics_frame  # the clap and face wind down

	print("Radial (gamepad)")
	await _send(_pad_button(JOY_BUTTON_A))
	var up := _pad_button(JOY_BUTTON_DPAD_UP)
	await _press(up)
	check(picker.is_open() and picker.style == WheelPicker.Style.RADIAL and picker.selected == -1,
		"on the pad D-pad up brings up the radial, nothing picked yet")
	check(controller.picking, "he stands still and his gaze lets go of the right stick meanwhile")
	for i in 30: await process_frame
	await _release(up)
	check(not picker.is_open() and picked[0] == &"" and not controller.picking, "held and let go with nothing picked: it goes, nothing done")
	await _send(up)
	check(picker.is_open(), "tapped, it stays up")
	await _send(up)
	check(not picker.is_open() and picked[0] == &"", "tapped again with nothing picked: it goes")
	await _press(up)
	# Slice 0 is straight up, counting clockwise.
	var aims := ""
	for i in Emotes.count():
		var lean := Vector2.UP.rotated(TAU * i / Emotes.count())
		var pushed := {"look_right": lean.x, "look_left": -lean.x, "look_back": lean.y, "look_forward": -lean.y}
		for a in pushed:
			if pushed[a] > 0.01: Input.action_press(a, pushed[a])
		await process_frame
		await process_frame
		for a in pushed: Input.action_release(a)
		if picker.selected != i:
			aims += "%d gave %d; " % [i, picker.selected]
	check(aims == "", "the stick picks the slice it points at %s" % aims)
	Input.action_press("look_forward")
	await process_frame
	await process_frame
	Input.action_release("look_forward")
	for i in 5: await process_frame
	check(picker.selected == 0, "it stays picked when the stick springs back")
	await _release(up)
	clapped = 0.0
	for i in 30:
		await process_frame
		clapped = maxf(clapped, visual.clap_smack())
	check(picked[0] == &"clap" and clapped > 0.5, "letting go does it: %s (%.2f)" % [picked[0], clapped])
	for i in 180: await physics_frame
	await _press(up)
	await _send(_pad_button(JOY_BUTTON_B))
	check(not picker.is_open(), "B puts it away")
	await _release(up)

	print("The list")
	var idles := ""
	for e in Emotes.LIST:
		if e[2] is StringName and (e[2] in IdleFidgets.FIDGETS or e[2] in IdleFidgets.WAVES):
			idles += "%s " % e[0]
	check(idles == "", "no idle animation is an emote %s" % idles)
	var missing := ""
	for i in picker.count():
		if picker.icon_of(i) == null:
			missing += "%s " % picker.id_of(i)
	check(missing == "", "every emote has a picture %s" % missing)

	print("Faces")
	check(Emotes.perform(player, &"smile"), "a face emote goes")
	var top := 0.0
	for i in 40:
		await process_frame
		top = maxf(top, visual.blinker.cheery)
	check(top > 0.99, "the eyes smile (%.2f)" % top)
	for i in int(Emotes.FACE_TIME * 60.0) + 30: await process_frame
	check(visual.blinker.cheery == 0.0, "and ease back after %.1f s" % Emotes.FACE_TIME)
	check(Emotes.perform(player, &"scowl"), "scowl")
	top = 0.0
	for i in 40:
		await process_frame
		top = maxf(top, visual.blinker.scowl)
	check(top > 0.95, "a full scowl (%.2f)" % top)
	player.ragdoll.go_limp(Vector3.ZERO)
	for i in 5: await physics_frame
	check(not Emotes.perform(player, &"smile"), "no emoting while limp")
	_finish()


func _press(event: InputEvent) -> void:
	event.pressed = true
	Input.parse_input_event(event)
	for i in 2: await process_frame


func _release(event: InputEvent) -> void:
	var up: InputEvent = event.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	for i in 2: await process_frame


func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	if event is InputEventMouseButton or event is InputEventJoypadButton or event is InputEventKey:
		var up: InputEvent = event.duplicate()
		up.pressed = false
		Input.parse_input_event(up)
	for i in 2: await process_frame


func _pad_button(button: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = true
	return e


func _key(key: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = key
	e.pressed = true
	return e


func _wheel(button: MouseButton) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = true
	return e


func _finish() -> void:
	print("Emotes: %s" % ("all passed" if failures == 0 else "%d failed" % failures))
	quit(1 if failures > 0 else 0)
