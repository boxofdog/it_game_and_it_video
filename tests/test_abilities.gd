extends SceneTree
## Run with --headless --fixed-fps 60 -s res://tests/test_abilities.gd.
## The ability picker, the emote picker's twin: G (the drum: the scroll
## wheel or arrows turn it) or the left trigger (the radial: the right
## stick picks). Subjugate takes the nearest villager in reach, Place block
## picks up a test block to put down with his powers, Cleanse brings the
## nearest subjugated one back; he turns to face whoever he subjugates or
## cleanses. Every ability has a picture. Only one picker is up at a time, and the
## abilities are the Imp's alone.

var failures := 0
var player: CharacterMotor
var villager: CharacterMotor
var brain: VillagerBrain
var picker: AbilityPicker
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
	villager = main.find_child("TestVillager", true, false)
	brain = villager.get_node("Brain")
	brain.set_mode(VillagerBrain.Mode.MOTIONLESS)
	picker = main.find_child("AbilityPicker", true, false) as AbilityPicker
	var emotes := main.find_child("EmotePicker", true, false) as EmotePicker
	var placer := main.find_child("EntityPlacer", true, false) as EntityPlacer
	check(picker != null and placer != null, "the UI has an ability picker, the world a placer")
	if picker == null or placer == null:
		_finish()
		return
	var modes := root.get_node("InputMode")
	var picked := [&""]
	picker.chosen.connect(func(id: StringName) -> void: picked[0] = id)
	var ahead := Basis(Vector3.UP, player.facing_yaw) * Vector3.FORWARD
	# Off to his side: he has to turn to face it.
	villager.teleport(player.global_position + Basis(Vector3.UP, player.facing_yaw) * Vector3.RIGHT * 2.0)
	for i in 20: await physics_frame

	print("Drum (mouse and keyboard)")
	var g := _key(KEY_G)
	await _send(g)
	check(picker.is_showing() and picker.last_icon() == null and picked[0] == &"", "before a first cast a tap stays open")
	picker.close()
	await _press(g)
	check(picker.is_open() and picker.style == WheelPicker.Style.DRUM and picker.count() == Abilities.count(),
		"holding G brings up the abilities drum (%d)" % picker.count())
	check(picker.selected == 0 and picker.id_of(0) == &"subjugate", "Subjugate first")
	var missing := ""
	for i in picker.count():
		if picker.icon_of(i) == null:
			missing += "%s " % picker.id_of(i)
	check(missing == "", "every ability has a picture %s" % missing)
	var turns := ""
	for i in Abilities.count():
		await _send(_wheel(MOUSE_BUTTON_WHEEL_DOWN))
		turns += "%d " % picker.selected
	check(turns == "1 2 3 0 ", "the wheel turns it round and round (%s)" % turns)
	await _release(g)
	check(picked[0] == &"subjugate" and brain.is_being_subjugated(), "letting go subjugates the villager beside him")
	for i in 40: await physics_frame
	check(_facing_off() < 10.0, "he turns to face it (%.0f° off)" % _facing_off())
	for i in 60 * 15:
		if not brain.is_being_subjugated():
			break
		await physics_frame
	check(villager.visual.get(&"subjugated") == true, "and leaves it subjugated")
	for i in 30: await physics_frame

	print("Radial (gamepad)")
	player.facing_yaw += 2.2  # looking well away
	for i in 5: await physics_frame
	var trigger := InputEventJoypadMotion.new()
	trigger.axis = JOY_AXIS_TRIGGER_LEFT
	trigger.axis_value = 1.0
	await _parse(trigger)
	check(modes.pad and picker.is_open() and picker.style == WheelPicker.Style.RADIAL and picker.selected == -1,
		"the left trigger brings up the radial, nothing picked yet")
	# Four slots: up, right, down, left.
	Input.action_press("look_left")
	for i in 3: await process_frame
	check(picker.selected == Abilities.count() - 1, "the stick to the left picks the last slot (%d)" % picker.selected)
	Input.action_press("look_back")
	Input.action_release("look_left")
	for i in 3: await process_frame
	check(picker.is_open() and picker.id_of(picker.selected) == &"cleanse", "round to down, Cleanse")
	Input.action_release("look_back")
	for i in 2: await process_frame
	check(not picker.is_open() and picked[0] == &"cleanse" and brain.is_being_cleansed(), "the stick springing back cleanses it")
	trigger.axis_value = 0.0
	picked[0] = &""
	await _parse(trigger.duplicate())
	check(not picker.is_open() and picked[0] == &"", "letting go of the trigger after does nothing more")
	var pattered := false
	for i in 40:
		await physics_frame
		pattered = pattered or player.turning_on_spot
	check(pattered and _facing_off() < 5.0, "turning round on the spot to face it (%.0f° off)" % _facing_off())
	Input.action_press("look_right")
	for i in 10: await physics_frame
	var held: float = absf(player.visual.head_look.y)
	for i in 60: await physics_frame
	var free: float = absf(player.visual.head_look.y)
	Input.action_release("look_right")
	check(held < 10.0 and free > 30.0, "eyes on it whatever the stick says, for a moment (%.0f° off, then %.0f°)" % [held, free])
	for i in 60 * 30:  # landing face down, it can take all its rolls over
		if not brain.is_being_cleansed():
			break
		await physics_frame
	check(villager.visual.get(&"subjugated") == false and not brain.is_being_cleansed(), "back to itself, up again")

	print("Place block")
	await _send(_key(KEY_W))  # back on the keyboard
	for i in 30: await physics_frame
	await _press(g)
	for i in 18: await process_frame
	check(picker.is_showing(), "holding G shows the picker")
	await _send(_key(KEY_UP))
	check(picker.selected == 1, "the up arrow turns it back to Place block")
	await _release(g)
	check(picked[0] == &"place_block" and placer.is_placing() and placer.placing == "test_cube", "releasing G picks up a block to place")
	await _send(g)
	check(not picker.is_open(), "no picker while he's placing")
	placer.cancel()
	for i in 10: await physics_frame

	print("One at a time, the Imp's alone")
	var b := _key(KEY_B)
	await _press(b)
	await _press(g)
	check(emotes.is_open() and not picker.is_open(), "with the emotes up, G does nothing")
	await _release(g)
	await _release(b)
	if emotes.is_open():
		emotes.close()
	controller.drive(villager)
	await _press(g)
	check(not picker.is_open(), "driving a villager, there are no abilities")
	await _release(g)
	controller.drive(null)
	villager.teleport(player.global_position + ahead * (Abilities.REACH + 2.0))
	for i in 20: await physics_frame
	await _press(g)
	await _send(_key(KEY_UP))
	await _release(g)
	check(picked[0] == &"subjugate" and picker.last_icon() == picker.icon_of(1), "a missed cast leaves the previous shortcut intact")
	await _send(g)
	check(placer.is_placing() and not picker.is_open(), "a quick tap still repeats Place Block")
	placer.cancel()
	check(not Abilities.use(player, &"subjugate") and not brain.is_being_subjugated(), "nobody in reach: nothing happens")
	_finish()


## How far (degrees) the Imp faces from the villager.
func _facing_off() -> float:
	var to := villager.global_position - player.global_position
	return rad_to_deg(absf(angle_difference(player.facing_yaw, atan2(-to.x, -to.z))))


func _press(event: InputEvent) -> void:
	event.pressed = true
	await _parse(event)


func _release(event: InputEvent) -> void:
	var up: InputEvent = event.duplicate()
	up.pressed = false
	await _parse(up)


## Pressed and let go at once.
func _send(event: InputEvent) -> void:
	event.pressed = true
	Input.parse_input_event(event)
	await _release(event)


## Sent from a process frame (one sent from a physics frame lands a frame
## later), then given two frames to take.
func _parse(event: InputEvent) -> void:
	await process_frame
	Input.parse_input_event(event)
	for i in 2: await process_frame


func _key(key: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = key
	return e


func _wheel(button: MouseButton) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = button
	return e


func _finish() -> void:
	print("Abilities: %s" % ("all passed" if failures == 0 else "%d failed" % failures))
	quit(1 if failures > 0 else 0)
