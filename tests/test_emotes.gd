extends SceneTree
## Run with --headless --fixed-fps 60 -s res://tests/test_emotes.gd.
## The emote picker: the controls in use (InputMode) follow whichever was
## touched last. Holding the emote button on a gamepad brings up the radial
## (the right stick picks a slot, and stops moving his gaze meanwhile); on
## mouse and keyboard the drum (the scroll wheel turns it, round and round).
## Letting go does the pick: a clip, a clap or a face, held a while. Let go
## with nothing picked, or cancel, and nothing happens.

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
	await _hold_emote(true)
	check(picker.is_open() and picker.style == EmotePicker.Style.DRUM, "holding the emote button brings up the drum")
	var first := picker.selected
	check(first >= 0, "with a pick in the middle straight away (%d)" % first)
	await _send(_wheel(MOUSE_BUTTON_WHEEL_DOWN))
	await _send(_wheel(MOUSE_BUTTON_WHEEL_DOWN))
	check(picker.selected == posmod(first + 2, Emotes.count()), "the scroll wheel turns it down a row a notch (%d)" % picker.selected)
	for i in 3:
		await _send(_wheel(MOUSE_BUTTON_WHEEL_UP))
	check(picker.selected == posmod(first - 1, Emotes.count()), "and back up, round past the top to the bottom (%d)" % picker.selected)
	var clap := Emotes.index_of(&"clap")
	picker.turn(clap - picker.selected)
	var picked := [&""]
	picker.chosen.connect(func(id: StringName) -> void: picked[0] = id)
	await _hold_emote(false)
	check(not picker.is_open() and picked[0] == &"clap", "letting go does the pick: clap")
	var clapped := 0.0
	for i in 30:
		await process_frame
		clapped = maxf(clapped, visual.clap_smack())
	check(clapped > 0.5, "and he claps (%.2f)" % clapped)
	await _hold_emote(true)
	check(picker.selected == clap, "it opens on the last one done")
	await _send(_wheel(MOUSE_BUTTON_WHEEL_UP))
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	picked[0] = &""
	await _send(right)
	await _hold_emote(false)
	check(not picker.is_open() and picked[0] == &"", "a right click puts it away, doing nothing")
	for i in 150: await physics_frame  # the clap winds down

	print("Radial (gamepad)")
	await _send(_pad_button(JOY_BUTTON_A))
	await _hold_emote(true)
	check(picker.is_open() and picker.style == EmotePicker.Style.RADIAL and picker.selected == -1,
		"on the pad it's the radial, nothing picked yet")
	check(controller.look_paused, "his gaze lets go of the right stick meanwhile")
	await _hold_emote(false)
	check(not picker.is_open() and picked[0] == &"" and not controller.look_paused, "let go with nothing picked: it goes, nothing done")
	await _hold_emote(true)
	# Up, round to the left: slot 0 is straight up, counting clockwise.
	var cases := [["look_forward", 0], ["look_right", Emotes.count() / 4], ["look_back", Emotes.count() / 2], ["look_left", Emotes.count() * 3 / 4]]
	var aims := ""
	for c in cases:
		Input.action_press(c[0])
		await process_frame
		await process_frame
		Input.action_release(c[0])
		if picker.selected != c[1]:
			aims += "%s gave %d, not %d; " % [c[0], picker.selected, c[1]]
	check(aims == "", "the stick picks the slot it points at %s" % aims)
	Input.action_press("look_forward")
	await process_frame
	await process_frame
	Input.action_release("look_forward")
	for i in 5: await process_frame
	check(picker.selected == 0, "it stays picked when the stick springs back")
	await _hold_emote(false)
	await process_frame
	check(picked[0] == Emotes.id_of(0) and visual.current == &"wave" and visual.is_playing_action(), "letting go does it: %s (%s)" % [picked[0], visual.current])
	for i in 60: await physics_frame
	await _hold_emote(true)
	var b := _pad_button(JOY_BUTTON_B)
	await _send(b)
	check(not picker.is_open(), "B puts it away")
	await _hold_emote(false)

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
	check(not Emotes.perform(player, &"wave"), "no emoting while limp")
	_finish()


func _hold_emote(down: bool) -> void:
	if down:
		Input.action_press(&"emote")
	else:
		Input.action_release(&"emote")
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
