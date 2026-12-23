extends SceneTree
## Physical presses across input contexts. A press consumed in one context
## must never act again when it opens or closes another.

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i in 30: await physics_frame
	var player := main.find_child("Player", true, false) as CharacterMotor
	var cam := player.get_viewport().get_camera_3d() as IsoCamera
	var menu := main.find_child("DebugMenu", true, false) as DebugMenu
	var hint := main.get_node("UI/Scaled/ControlsHint") as Label
	var picker := main.find_child("AbilityPicker", true, false) as AbilityPicker
	var placer := main.find_child("EntityPlacer", true, false) as EntityPlacer
	var stash := player.get_node("Stash") as VoidStash
	var chosen := []
	picker.chosen.connect(func(id: StringName) -> void: chosen.append(id))
	var stick := menu.spawn_stick()
	for i in 45: await physics_frame
	var yaw := cam._yaw_goal
	await _tap(_key(KEY_E))
	check(is_equal_approx(cam._yaw_goal - yaw, deg_to_rad(45)) and not stash.busy, "E rotates without stashing")
	check("RMB/F stash/drop" in hint.text and "LMB/Space take/use" in hint.text, "keyboard and mouse item hints")
	await _tap(_key(KEY_SPACE))
	await _tap(_key(KEY_Q))
	check(player.hands.held == stick and is_equal_approx(yaw, cam._yaw_goal), "camera turns leave the stick in hand")

	await _send(_key(KEY_UP))
	await _send(_key(KEY_G))
	var repeat_up := _key(KEY_UP)
	repeat_up.echo = true
	await _send(repeat_up)
	await _send(_key(KEY_UP), false)
	check(picker.selected == 0, "a movement key repeating into a new picker cannot turn it")
	for i in 20: await process_frame
	await _tap(_key(KEY_F))
	check(player.hands.held == stick and picker.is_open(), "F cannot drop through the picker")
	await _send(_key(KEY_G), false)
	check(not picker.is_open() and chosen.is_empty(), "holding and releasing G alone casts nothing")
	await _tap(_key(KEY_B))
	await _tap(_mouse(MOUSE_BUTTON_RIGHT))
	check(player.hands.held == stick and not player.get_node("Controller").picking, "right click only cancels the emote picker")

	await _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await _axis(JOY_AXIS_RIGHT_X, 1.0)
	check(player.sprinting and "RT sprint" in hint.text and "Y stash/drop" in hint.text, "RT sprints while looking and shows pad hints")
	await _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await _tap(_pad(JOY_BUTTON_Y))
	check(picker.is_open() and player.hands.held == stick, "Y cannot drop through the picker")
	await _axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	check(not player.sprinting, "letting go of RT stops sprint even while picking")
	for i in 18: await process_frame
	check(picker.selected == -1, "a stick already held for gaze never selects a slice")
	await _axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await _axis(JOY_AXIS_RIGHT_X, 0.0)
	check(not placer.is_placing() and chosen.is_empty(), "no cast on trigger release")

	await _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await _axis(JOY_AXIS_RIGHT_X, 1.0)
	await _tap(_pad(JOY_BUTTON_A))
	await _axis(JOY_AXIS_RIGHT_X, 0.0)
	await _axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	check(placer.is_placing() and placer.valid and placer.placed_ids().is_empty(), "A opens a valid preview without placing")
	await _tap(_pad(JOY_BUTTON_B))
	check(not placer.is_placing() and placer.placed_ids().is_empty(), "B cancels the preview")
	await _axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	check(not picker.is_showing() and "RT sprint" in hint.text, "quick LT does not flash the picker or hints")
	await _axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	check(placer.is_placing() and chosen.size() == 2, "a tap on LT repeats the last cast once")
	await _tap(_pad(JOY_BUTTON_B))
	await _send(_key(KEY_G))
	check(not picker.is_showing(), "quick G does not flash the picker")
	await _send(_key(KEY_G), false)
	check(placer.is_placing() and chosen.size() == 3 and placer.placed_ids().is_empty(), "G repeats the pad choice without placing")
	placer.cancel()
	await _send(_key(KEY_G))
	await _tap(_key(KEY_ESCAPE))
	await _send(_key(KEY_G), false)
	check(not placer.is_placing() and chosen.size() == 3, "cancel during a tap prevents a cast")
	await _send(_key(KEY_G))
	for i in 18: await process_frame
	await _send(_key(KEY_G), false)
	check(not placer.is_placing() and chosen.size() == 3, "a hold without a selection does not repeat")
	for button in [_mouse(MOUSE_BUTTON_LEFT), _key(KEY_SPACE), _pad(JOY_BUTTON_A)]:
		await _send(_key(KEY_G))
		for i in 18: await process_frame
		check(picker.is_showing() and picker.id_of(picker.selected) == &"place_block", "cube is the remembered preview")
		await _tap(_mouse(MOUSE_BUTTON_LEFT))
		await _send(_key(KEY_G), false)
		check(placer.is_placing() and placer.valid and placer.placed_ids().is_empty(), "one click only opens placement")
		await _tap(button)
		check(not placer.is_placing() and placer.placed_ids().size() == 1, "a new press places once (%s)" % button.as_text())
		menu.clear_placed()

	placer.begin("test_pond")
	await _tap(_key(KEY_F))
	await _tap(_mouse(MOUSE_BUTTON_RIGHT))
	check(not placer.is_placing() and player.hands.held == stick, "map tilt and right-click cancel leave the item alone")
	await _tap(_key(KEY_F))
	check(player.hands.held == null and is_equal_approx(cam._yaw_goal, yaw), "F drops without rotating")
	for i in 45: await physics_frame
	await _tap(_mouse(MOUSE_BUTTON_RIGHT))
	check(stash.busy, "right click stashes in exploration")
	for i in 120: await physics_frame
	check(_key(KEY_TAB).is_action("inventory") and _pad(JOY_BUTTON_X).is_action("inventory") and not _pad(JOY_BUTTON_X).is_action("sprint"), "Tab and X are reserved for inventory")
	var map := main.get_node("UI/Scaled/CornerHUD/Map") as TextureRect
	check(map.modulate.a == 1.0, "map visible at rest")
	Input.action_press("move_right")
	for i in 8: await physics_frame
	check(map.modulate.a > 0 and map.modulate.a < 1, "map fades gradually")
	for i in 20: await physics_frame
	check(map.modulate.a == 0 and map.get_parent().modulate.a == 1, "only the map disappears during travel")
	Input.action_release("move_right")
	for i in 75: await physics_frame
	check(map.modulate.a == 1.0, "map returns after stopping")
	print("Controls: %d failing" % failures)
	quit(1 if failures else 0)


func _key(key: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = key
	return e


func _mouse(button: MouseButton) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.position = Vector2(root.size) * 0.5
	return e


func _pad(button: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	return e


func _axis(axis: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	Input.parse_input_event(e)
	for i in 3: await process_frame


func _tap(event: InputEvent) -> void:
	await _send(event)
	await _send(event.duplicate(), false)


func _send(event: InputEvent, down := true) -> void:
	event.pressed = down
	Input.parse_input_event(event)
	for i in 3: await process_frame
