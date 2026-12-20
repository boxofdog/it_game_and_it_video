extends SceneTree
## Run with --headless --fixed-fps 60 -s res://tests/test_debug_menu.gd.
## The debug menu opens and pauses, teleports, plays idles, and its toggles
## reach the camera; the idle readout follows the schedule. The cast: driving
## the villager, taking either character out of the world.

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i in 10: await physics_frame
	var menu: DebugMenu = main.find_child("DebugMenu", true, false)
	var player: CharacterMotor = main.find_child("Player", true, false)
	var grid: WorldGrid = main.find_child("WorldGrid", true, false)
	var fid: IdleFidgets = player.get_node("IdleFidgets")
	check(menu != null and not menu.is_open(), "the menu is there, closed")
	check(InputMap.has_action("debug_menu"), "it has an input action")
	var shown: String = (menu.find_child("Version", true, false) as Label).text
	var version: String = ProjectSettings.get_setting("application/config/version", "")
	check(version != "" and shown.contains(version) and shown.contains("build "), "it shows the version and build (%s)" % shown)

	var press := InputEventAction.new()
	press.action = &"debug_menu"
	press.pressed = true
	Input.parse_input_event(press)
	for i in 3: await process_frame
	check(menu.is_open() and paused, "the action opens it and pauses the game")
	# Every tab fits the panel's width: nothing inside needs more room than
	# the panel has (UI space, scaled to any screen), so it can't push the
	# panel off the right edge.
	var panel := menu.find_child("Panel", true, false) as PanelContainer
	var room := DebugMenu.PANEL_WIDTH - panel.get_theme_stylebox("panel").get_minimum_size().x
	var widest := 0.0
	var culprit := ""
	for t in menu.tab_count():
		menu.show_tab(t)
		var page := (menu.find_child("Tabs", true, false) as TabContainer).get_current_tab_control()
		for c: Control in page.find_children("*", "Control", true, false):
			if c.get_combined_minimum_size().x > widest and not c is ScrollContainer:
				widest = c.get_combined_minimum_size().x
				culprit = "%s in tab %d" % [c.name, t]
	var title_row := (panel.get_child(0) as Control).get_combined_minimum_size().x
	check(widest <= room and title_row <= room and panel.offset_right - panel.offset_left <= DebugMenu.PANEL_WIDTH + 0.5,
			"every tab fits the panel (widest %.0f px, %s; room %.0f)" % [maxf(widest, title_row), culprit, room])
	# Each tab's buttons sit clear of the scroll's edges, outline and all.
	var tabs := menu.find_child("Tabs", true, false) as TabContainer
	var clipped := ""
	for t in menu.tab_count():
		menu.show_tab(t)
		for i in 2: await process_frame
		var scroll := tabs.get_current_tab_control() as ScrollContainer
		var first: Button = menu._tab_first[t]
		var focus := first.get_theme_stylebox(&"focus") as StyleBoxFlat
		var reach := 0.0
		if focus:
			for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
				reach = maxf(reach, focus.get_expand_margin(side))
		# In the scroll's own units (the test window scales the UI down).
		var at := scroll.get_global_transform().affine_inverse() * first.get_global_transform().origin
		var outline := Rect2(at, first.size).grow(reach)
		if outline.position.x < 0.0 or outline.position.y < 0.0 or outline.end.x > scroll.size.x:
			clipped += "%s (tab %d: %s in %s) " % [first.text, t, outline, scroll.size]
	check(clipped == "", "focused buttons' outlines aren't cut off at the edges %s" % clipped)
	# A gamepad: the bumpers flip through the tabs, round and round, onto
	# each one's first button; A presses it.
	var pad := func(button: JoyButton) -> void:
		for down in [true, false]:
			var e := InputEventJoypadButton.new()
			e.button_index = button
			e.pressed = down
			Input.parse_input_event(e)
		for i in 3: await process_frame
	menu.show_tab(0)
	await pad.call(JOY_BUTTON_RIGHT_SHOULDER)
	check(tabs.current_tab == 1 and menu._tab_first[1].has_focus(), "the right bumper goes to the next tab, onto its first button")
	await pad.call(JOY_BUTTON_LEFT_SHOULDER)
	await pad.call(JOY_BUTTON_LEFT_SHOULDER)
	check(tabs.current_tab == menu.tab_count() - 1, "the left bumper goes back, round to the last tab")
	menu.show_tab(0)
	menu.teleport(DebugMenu.STATIONS[1][1])
	menu._tab_first[0].grab_focus()
	await pad.call(JOY_BUTTON_A)
	check(grid.world_to_cell(player.global_position) == DebugMenu.STATIONS[0][1] and menu.is_open(), "A presses the focused button (%s)" % menu._tab_first[0].text)
	menu.show_tab(0)

	for s in DebugMenu.STATIONS:
		menu.teleport(s[1])
		check(grid.world_to_cell(player.global_position) == s[1] and grid.is_walkable(s[1]), "teleports to %s, on walkable ground" % s[0])
	menu.teleport(DebugMenu.STATIONS[0][1])
	await menu.go_inside()
	for i in 60: await physics_frame
	var transit := get_first_node_in_group(InteriorTransit.GROUP) as InteriorTransit
	check(transit != null and transit.inside != null and not menu.is_open(), "Inside the house goes in through the door")
	menu.teleport(DebugMenu.STATIONS[0][1])
	var view_cam := player.get_viewport().get_camera_3d()
	check(transit.inside == null and view_cam.environment == null and grid.world_to_cell(player.global_position) == DebugMenu.STATIONS[0][1], "a teleport from inside lands outdoors, back under the world's sky")
	menu.set_open(true)
	for i in 3: await process_frame

	menu.set_world_curve(false)
	var cam := player.get_viewport().get_camera_3d() as IsoCamera
	check(not cam.world_curve_enabled, "world curve toggles off")
	menu.set_world_curve(true)
	menu.set_world_outline(false)
	check(not (cam.get_node("ScreenOutline") as Node3D).visible, "world outline toggles off")
	menu.set_world_outline(true)
	var ctrl := player.get_node("Controller")
	menu.set_cursor_look(false)
	check(not ctrl.mouse_look, "cursor look toggles off (he looks where he's going)")
	menu.set_cursor_look(true)
	check(ctrl.mouse_look, "and back on")
	menu.set_speed(0.5)
	check(is_equal_approx(Engine.time_scale, 0.5), "game speed changes")
	menu.set_speed(1.0)

	menu.play_idle(&"fidget_sneeze")
	check(not menu.is_open() and not paused, "playing an idle closes the menu")
	for i in 3: await physics_frame
	check(player.visual.is_playing_action() and player.visual.current == &"fidget_sneeze", "and plays it")
	for i in 600:
		await physics_frame
		if not player.visual.is_playing_action(): break

	menu.set_quick_idles(true)
	check(fid.first_wait == DebugMenu.QUICK_IDLE and fid.gap == DebugMenu.QUICK_IDLE, "quick idles shorten the rhythm")
	check(fid.describe().begins_with("fidget 1/5 in"), "the readout says what's next (%s)" % fid.describe())
	menu.set_quick_idles(false)
	check(fid.first_wait == 20.0 and fid.gap == 20.0, "and back to the steady 20 s")
	menu.set_info(true)
	for i in 2: await process_frame
	check(menu._info.text.contains("idle") and menu._info.text.contains("tile"), "the info readout shows tile and idle (%s)" % menu._info.text.replace("\n", " | "))

	print("Villager animations")
	var brain: VillagerBrain = get_first_node_in_group(&"villager_brain")
	var villager := brain.get_parent() as CharacterMotor
	var vv := villager.visual
	var missing := DebugMenu.VILLAGER_ANIMS.filter(func(c): return not vv.has_clip(c[1]))
	check(missing.is_empty(), "every clip on the villagers' list is in the villager model (missing %s)" % [missing])
	menu.play_villagers(&"fidget_dust")
	await physics_frame
	check(vv.is_playing_action() and vv.current == &"fidget_dust" and villager.frozen, "a villager plays one where it stands")
	for i in 60 * 10:
		await physics_frame
		if not villager.frozen: break
	check(not villager.frozen and not vv.is_playing_action(), "then carries on")
	var scowl_mesh: MeshInstance3D = null
	for m in vv.find_children("*", "MeshInstance3D", true, false):
		if (m as MeshInstance3D).find_blend_shape_by_name(&"scowl") >= 0:
			scowl_mesh = m
	check(scowl_mesh != null, "the villager's head has a scowl")
	menu.set_villager_scowl(true)
	for i in 3: await physics_frame
	check(scowl_mesh != null and scowl_mesh.get_blend_shape_value(scowl_mesh.find_blend_shape_by_name(&"scowl")) > 0.9, "the Scowl toggle holds it")
	menu.set_villager_scowl(false)
	for i in 3: await physics_frame
	check(scowl_mesh != null and scowl_mesh.get_blend_shape_value(scowl_mesh.find_blend_shape_by_name(&"scowl")) == 0.0, "and lets it go")
	var cheery_idx := scowl_mesh.find_blend_shape_by_name(&"cheery") if scowl_mesh else -1
	check(cheery_idx >= 0, "the villager's head has cheery eyes")
	menu.set_villager_cheery(true)
	for i in 30: await physics_frame
	check(cheery_idx >= 0 and scowl_mesh.get_blend_shape_value(cheery_idx) > 0.99, "the Cheery eyes toggle smiles them in")
	menu.set_villager_cheery(false)
	for i in 30: await physics_frame
	check(cheery_idx >= 0 and scowl_mesh.get_blend_shape_value(cheery_idx) == 0.0, "and back out")
	var annoyed_idx := scowl_mesh.find_blend_shape_by_name(&"annoyed") if scowl_mesh else -1
	menu.set_villager_annoyed(true)
	for i in 30: await physics_frame
	check(annoyed_idx >= 0 and scowl_mesh.get_blend_shape_value(annoyed_idx) > 0.99, "the Annoyed eyes toggle furrows its brow")
	menu.set_villager_annoyed(false)
	for i in 30: await physics_frame
	check(annoyed_idx >= 0 and scowl_mesh.get_blend_shape_value(annoyed_idx) == 0.0, "and back out")
	menu.set_villager_annoyed_mood(true)
	for i in 30: await physics_frame
	check(brain.is_annoyed() and villager.swats_pokes and annoyed_idx >= 0 and scowl_mesh.get_blend_shape_value(annoyed_idx) > 0.99,
		"Annoyed (mood): brow furrowed and swatting pokes")
	menu.set_villager_annoyed_mood(false)
	for i in 30: await physics_frame
	check(not brain.is_annoyed() and not villager.swats_pokes and scowl_mesh.get_blend_shape_value(annoyed_idx) == 0.0, "and calmed")
	brain.set_mode(VillagerBrain.Mode.TESTING)
	menu.grumpy_villagers()
	var stomped := false
	var held := 1.0
	for i in 60 * 6:
		await physics_frame
		stomped = stomped or vv.current == &"stomp_walk"
		held = minf(held, scowl_mesh.get_blend_shape_value(scowl_mesh.find_blend_shape_by_name(&"scowl")) if scowl_mesh else 0.0)
	check(stomped and held > 0.9, "Grumpy: it sets off stomping, scowling all the way (lowest %.2f)" % held)
	brain.set_mode(VillagerBrain.Mode.STATIC)

	print("Cast")
	menu.set_open(false)
	var controller := player.get_node("Controller")
	controller.process_mode = Node.PROCESS_MODE_INHERIT
	cam = player.get_viewport().get_camera_3d()
	menu.set_control_villager(true)
	check(controller.motor == villager and cam.target == villager and brain.process_mode == Node.PROCESS_MODE_DISABLED, "Control the villager: the controls and camera go to it, its brain sleeps")
	var imp_from := player.global_position
	var v_from := villager.global_position
	Input.action_press("move_forward")
	for i in 90: await physics_frame
	Input.action_release("move_forward")
	check(villager.global_position.distance_to(v_from) > 0.5 and player.global_position.distance_to(imp_from) < 0.05,
		"it walks where you steer (%.1f m) and the Imp stays put" % villager.global_position.distance_to(v_from))
	menu.set_imp_present(false)
	for i in 10: await physics_frame
	var smoke_shown := false
	for n in player.find_children("*", "GeometryInstance3D", true, false):
		smoke_shown = smoke_shown or (n as Node3D).is_visible_in_tree()
	check(not player.present and not smoke_shown and player.collision_layer == 0 and controller.motor == villager,
		"take the Imp out: nothing of him shows (smoke included), nothing hits him, you keep the villager")
	Input.action_press("move_back")
	for i in 20: await physics_frame
	Input.action_release("move_back")
	check(villager.global_position.distance_to(v_from) < villager.global_position.distance_to(v_from + Vector3(1000, 0, 0)) and controller.process_mode != Node.PROCESS_MODE_INHERIT, "and the controls still work without him")
	menu.set_villager_present(false)
	check(not villager.present and player.present and controller.motor == player and cam.target == player, "take the villager out too: the Imp comes back with the controls")
	menu.set_villager_present(true)
	check(villager.present and villager.collision_layer != 0 and brain.process_mode != Node.PROCESS_MODE_DISABLED, "and back in, its brain awake")
	controller.process_mode = Node.PROCESS_MODE_DISABLED

	print("Items")
	var stick := menu.spawn_stick()
	for i in 90:
		await physics_frame
		if stick.freeze:
			break
	check(stick != null and stick.freeze and stick.global_position.distance_to(player.global_position) < 1.0, "A stick here: one lands at the Imp's feet")
	brain.set_mode(VillagerBrain.Mode.MOTIONLESS)  # a static one pops home when moved
	villager.teleport(stick.global_position + Vector3(0.3, 0.05, 0.0))
	for i in 5: await physics_frame
	menu.villagers_pick_up_or_drop()
	check(villager.hands.held == stick, "Villager: pick up/drop picks it up")
	menu.villagers_use_item()
	check(stick.poking(), "Villager: use it pokes")
	menu.villagers_pick_up_or_drop()
	check(villager.hands.held == null, "and pick up/drop drops it")
	brain.set_mode(VillagerBrain.Mode.STATIC)

	print("ALL PASSED" if failures == 0 else "FAILED: %d" % failures)
	quit(failures)
