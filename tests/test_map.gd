extends SceneTree
## Full map flight, live world rendering, projection, and input handoff.

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures += 1


func _tap(code: int, pad := false) -> void:
	for down in [true, false]:
		var event
		if pad:
			event = InputEventJoypadButton.new()
			event.button_index = code
		else:
			event = InputEventKey.new()
			event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		for i in 2: await process_frame


func _initialize() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate() as PixelDisplay
	root.add_child(main)
	for i in 20: await physics_frame
	root.size = Vector2i(1920, 1080)
	for i in 4: await process_frame
	var grid := get_first_node_in_group("world_grid") as WorldGrid
	var player := get_first_node_in_group("player") as CharacterMotor
	var villager := get_first_node_in_group("villager_brain").get_parent() as CharacterMotor
	var cam := main.world.get_camera_3d() as IsoCamera
	var view := main.ui.get_node("MapView")
	var placer := get_first_node_in_group("entity_placer") as EntityPlacer
	var cluster: Array[Rect2] = []
	for i in 3:
		cluster.append(view._free_pin(Vector2(500, 500), cluster))
	check(not cluster[0].intersects(cluster[1]) and not cluster[0].intersects(cluster[2]) and not cluster[1].intersects(cluster[2]), "three pins sharing a tile stay distinct")
	var old_basis := cam.global_basis
	var scale_before := main.pixel_scale
	await _tap(KEY_M)
	check(cam.map_open and view.visible and cam.size > cam.zoom and cam.current_pitch() > -90.0, "M starts a flight")
	for i in 55: await process_frame
	check(not main.world.disable_3d and cam.overlook_weight == 1 and not cam.overlook and cam.global_basis.z.is_equal_approx(Vector3.UP), "straight overhead, outside build mode")
	check(cam.global_basis.y.is_equal_approx(Vector3.FORWARD) and cam._curve_radius == 0.0, "north up and flat")
	check(not placer.begin("test_pond"), "full map blocks placement")
	var span := Vector3(grid.width, 0, grid.depth) * grid.TILE_SIZE
	var rect := Rect2(Vector2.ZERO, main.ui.size)
	for side in [-0.5, 0.5]:
		check(rect.has_point(main.world_to_ui(grid.global_position + span * side)), "map corner %s inside screen" % side)
	check(cam.map_weight() == 1.0 and main.pixel_scale == 5 and main.world.size.y == 218, "overhead view coarsens the live viewport (%s, scale %d, weight %.2f)" % [main.world.size, main.pixel_scale, cam.map_weight()])
	check(main.world.get_camera_3d() == cam and grid.terrain_mesh_instance().is_visible_in_tree(), "same camera and terrain remain live")
	var cell := Vector2i(28, 19)
	var original := grid.terrain_mesh_instance().mesh
	grid.set_level(cell, grid.get_level(cell) + 1)
	grid.rebuild()
	check(grid.terrain_mesh_instance().mesh != original and not main.world.disable_3d, "terrain rebuild replaces the mesh in view")
	var start := player.global_position
	var pin: Vector2 = view.marker_position(player)
	check(pin.distance_to(main.world_to_ui(start)) < 1.0, "pin projects to the actual feet")
	Input.action_press("move_right")
	await _tap(KEY_G)
	await _tap(KEY_B)
	await _tap(KEY_Q)
	for i in 18: await physics_frame
	Input.action_release("move_right")
	check(player.global_position.x > start.x and view.marker_position(player).x > pin.x, "Imp travels east across the fixed map")
	check(not player.get_node("Controller").picking and cam.map_open and cam.global_basis.y.is_equal_approx(Vector3.FORWARD), "pickers and camera turn disabled")
	var npc_pin: Vector2 = view.marker_position(villager)
	villager.teleport(villager.global_position + Vector3(0, 0, 2))
	for i in 2: await process_frame
	check(view.marker_position(villager).y > npc_pin.y, "NPC pin follows world Z")
	await _tap(JOY_BUTTON_B, true)
	for i in 46: await process_frame
	check(not main.world.disable_3d and not cam.showing_map() and not view.visible and cam.global_basis.is_equal_approx(old_basis) and cam.size == cam.zoom, "B restores the prior camera")
	check(main.pixel_scale == scale_before and cam.map_weight() == 0.0 and main.game_view.material == null, "normal pixel density and shading restored")
	await _tap(JOY_BUTTON_DPAD_DOWN, true)
	check(cam.map_open, "D-pad down opens the map")
	await _tap(JOY_BUTTON_DPAD_DOWN, true)
	for i in 12: await process_frame
	check(not cam.showing_map() and main.ui.get_node("CornerHUD").visible, "second tap reverses flight and restores HUD")
	placer.begin("test_pond")
	await _tap(KEY_M)
	check(placer.is_placing() and cam.overlook and not cam.map_open, "placing takes priority")
	placer.cancel()
	for i in 45: await process_frame
	await _tap(KEY_B)
	await _tap(KEY_M)
	check(not cam.map_open and player.get_node("Controller").picking, "open picker takes priority")
	await _tap(KEY_ESCAPE)
	await _tap(KEY_M)
	await _tap(KEY_F1)
	check(paused and not cam.showing_map(), "debug menu can take over")
	paused = false
	print("Full map: %d failing" % failures)
	quit(1 if failures else 0)
