extends SceneTree
## A full range session with its own disposable slot. No real-time waits.
var failures := 0


func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		failures += 1


func write_data(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()


func _initialize() -> void:
	var slot := "test_world_%d" % Time.get_ticks_usec()
	var path := SaveFile.slot_path(slot)
	var game := root.get_node("GameState")
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i in 5: await physics_frame
	var grid: WorldGrid = main.find_child("WorldGrid", true, false)
	var menu: DebugMenu = main.find_child("DebugMenu", true, false)
	var player: CharacterMotor = main.find_child("Player", true, false)
	var clock: WorldClock = game.clock
	game.start_session(grid, slot)
	game.villagers.arrive("villager_1")
	check(game.seconds_away == 0 and game.last_logout == 0, "new game has no absence")
	menu.set_open(true)
	player.facing_yaw = 0.0
	for button in menu.find_children("*", "Button", true, false):
		if button.text == "18:00":
			button.pressed.emit()
	check(clock.calendar().hour == 18, "debug controls work while paused")
	clock.set_time(23, 59)
	var day: int = clock.calendar().day
	clock.advance_minutes(2)
	check(clock.calendar().day != day and clock.calendar().hour == 0, "midnight rolls the calendar forward")
	clock.advance_minutes(-2)
	check(clock.calendar().day == day, "negative steps cross midnight")
	clock.reset()
	check(absi(clock.now() - clock.local_seconds()) <= 1, "returns to local time")
	clock.advance_minutes(75)
	var a := Vector2i(27, 20)
	var b := a + Vector2i.RIGHT
	menu._edit_tile("Path")
	menu._edit_tile("Bench")
	var id := grid.objects.id_at(a)
	check(id != "" and grid.objects.id_at(b) == id and not grid.is_walkable(b), "both footprint cells resolve one ID and block walking")
	check(grid.objects.place(grid, "block", b) == "", "rejects overlap")
	check(not grid.objects.move(grid, id, a, 1) and grid.objects.id_at(b) == id, "failed rotation onto spawn is atomic")
	grid.set_kind(b, WorldGrid.Kind.WATER)
	check(grid.get_kind(b) != WorldGrid.Kind.WATER, "occupied terrain protected")
	var c := Vector2i(29, 19)
	grid.set_tree(c, true)
	check(not grid.objects.can_place(grid, "block", c), "rejects tree")
	grid.set_tree(c, false)
	grid.set_level(c, 1)
	check(not grid.objects.can_place(grid, "bench", c), "rejects uneven levels")
	grid.set_ramp(c, 0, WorldGrid.Dir.NORTH, 1, 2, true)
	grid.set_kind(c + Vector2i.LEFT, WorldGrid.Kind.LAKE)
	grid.set_lake_depth(c + Vector2i.LEFT, 0.37)
	grid.set_tree(c + Vector2i.RIGHT, true)
	grid.rebuild()
	check(game.checkpoint() == OK, "checkpoint")
	menu._edit_tile("Remove")
	check(grid.is_walkable(b), "removal releases full footprint")
	menu._load_world()
	menu.set_open(false)
	for i in 3: await physics_frame
	check(grid.objects.id_at(b) == id and grid.get_kind(a) == WorldGrid.Kind.PATH, "F1 reload restores objects and terrain")
	var top := grid.cell_to_world(b) + Vector3.UP
	var hit := grid.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(top, top - Vector3.UP * 2))
	check(not hit.is_empty() and hit.collider.name == id, "restored footprint has physics collision")
	check(grid.objects.move(grid, id, Vector2i(25, 19), 1) and grid.objects.id_at(Vector2i(25, 20)) == id and grid.is_walkable(a), "move and rotation keep ID")
	var before := int(Time.get_unix_time_from_system())
	game.end_session()
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	check(saved.logout_at >= before and saved.logout_at <= Time.get_unix_time_from_system() and not saved.session_open, "logout records real UTC despite debug time")
	saved.logout_at -= 7200
	write_data(path, saved)
	main.queue_free()
	await process_frame
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i in 3: await physics_frame
	grid = main.find_child("WorldGrid", true, false)
	game.new_game()
	game.start_session(grid, slot)
	check(game.seconds_away >= 7200 and game.seconds_away < 7220 and not game.estimated_away, "measures two hours offline")
	check(clock.offset_seconds == 4500 and game.villagers.has("villager_1"), "clock offset and villagers survive")
	check(grid.objects.id_at(Vector2i(25, 20)) == id and grid.has_tree(c + Vector2i.RIGHT) and is_equal_approx(grid.get_lake_depth(c + Vector2i.LEFT), 0.37) and grid.stair_run_at(grid.cell_to_world(c)) != null, "rotation, trees, depth and stairs survive")
	saved.session_open = true
	saved.saved_at = int(Time.get_unix_time_from_system()) - 300
	write_data(path, saved)
	check(game.load_slot(slot).is_empty() and game.estimated_away and game.seconds_away >= 300 and game.seconds_away < 320, "interrupted session uses checkpoint")
	saved.saved_at += 10000
	write_data(path, saved)
	check(game.load_slot(slot).is_empty() and game.seconds_away == 0, "backward system time cannot give negative elapsed time")
	var original: VillagerState = game.villagers
	saved.world.objects.records[id].x = -1
	saved.clock_offset = 0
	write_data(path, saved)
	check(not game.load_slot(slot).is_empty() and game.villagers == original and clock.offset_seconds == 4500 and grid.objects.id_at(Vector2i(25, 20)) == id, "corrupt footprint leaves game intact")
	write_data(path, {"format": SaveFile.FORMAT, "version": 2, "villagers": saved.villagers})
	check(game.load_slot(slot).is_empty() and game.villagers.has("villager_1") and clock.offset_seconds == 0 and game.seconds_away == 0 and grid.objects.id_at(Vector2i(25, 20)) == "", "v2 starts with original terrain and no invented absence")
	main.queue_free()
	await process_frame
	await process_frame
	var final_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	check(final_data.logout_at > 0 and not final_data.session_open, "scene exit saves logout")
	DirAccess.remove_absolute(path)
	quit(1 if failures else 0)
