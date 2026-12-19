extends SceneTree
## Run with --headless --fixed-fps 60 -s res://tests/test_interiors.gd.
## Walking into the range house's front door takes the player inside a room
## and walking out its doormat brings them back out the same door.

var failures := 0
var player: CharacterMotor


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i in 10: await physics_frame
	player = main.find_child("Player", true, false)
	player.get_node("Controller").process_mode = Node.PROCESS_MODE_DISABLED
	player.get_node("IdleFidgets").process_mode = Node.PROCESS_MODE_DISABLED
	var villager: CharacterMotor = main.find_child("TestVillager", true, false)
	villager.get_node("Brain").set_mode(VillagerBrain.Mode.STATIC)
	var door: HouseDoor = main.find_child("FrontDoor", true, false)
	var cam: Camera3D = player.get_viewport().get_camera_3d()
	check(door != null, "the range house has a front door")
	var sun: DirectionalLight3D = main.find_child("Sun", true, false)
	var out := door.global_basis.z
	var front := door.global_position + out * 1.6 + Vector3.UP * 0.05

	print("Brushing past")
	var side := out.cross(Vector3.UP)
	player.teleport(front - side * 1.5 - out * 0.9)
	await _steer(side, 90)
	var transit := tree_transit()
	check(transit == null or transit.inside == null, "walking across the door front doesn't go in")

	print("Going in")
	player.teleport(front)
	await _steer(-out, 120)
	transit = tree_transit()
	check(transit != null and transit.inside != null, "walking into the door goes inside")
	if transit == null or transit.inside == null:
		_finish()
		return
	var room := transit.inside
	check(player.global_position.distance_to(room.global_position) < 4.0, "the player is in the room (%.1f m from its middle)" % player.global_position.distance_to(room.global_position))
	check(player.global_position.distance_to(door.global_position) > 100.0, "the room is far off the map")
	check(cam.environment == room.environment, "the camera takes the room's environment")
	check(not cam.world_curve_enabled, "the world is flat indoors (big flat faces don't sag)")
	check(sun.visible and not (sun.light_cull_mask & InteriorTransit.INDOOR_LAYER), "the sun stays up outside but skips the indoor layer")
	check(player.visual.find_children("*", "GeometryInstance3D", true, false).all(func(g: GeometryInstance3D) -> bool: return g.layers == InteriorTransit.INDOOR_LAYER), "the player is drawn on the indoor layer")

	var copy := sun.get_parent().get_node_or_null(NodePath(sun.name + "ForWindows")) as DirectionalLight3D
	check(sun.layers == InteriorTransit.SUN_LAYER and copy != null and not copy.shadow_enabled and copy.layers & 1,
			"windows get a shadowless copy of the sun (shadow maps cost a frame per window)")

	print("Windows")
	var house := door.house()
	var windows := room.windows()
	check(windows.size() == 2, "the room has two windows (%d)" % windows.size())
	for w in windows:
		var room_local := room.global_transform.affine_inverse() * w.global_position
		var glass_out := house.global_transform * Vector3(room_local.x, w.view_height, room_local.z)
		var c := w.camera
		var near_middle := c.global_transform * Vector3(c.frustum_offset.x, c.frustum_offset.y, -c.near)
		check(c.projection == Camera3D.PROJECTION_FRUSTUM and near_middle.distance_to(glass_out) < 0.01,
				"%s: the view's near plane is the glass, laid on the real house %.1f m up" % [w.name, w.view_height])
		check(absf(c.size - w.size.y) < 0.001, "%s: the near plane is the glass's size" % w.name)
		var back := house.global_basis * room.global_basis.inverse() * -w.global_basis.z
		check((-c.global_basis.z).dot(back) > 0.99, "%s looks out through its glass" % w.name)
		check(not (c.cull_mask & IsoCamera.SCREEN_PASS_LAYER) and not (c.cull_mask & InteriorTransit.INDOOR_LAYER), "%s leaves out the outline pass and the room" % w.name)
		check(w.viewport.world_3d == null and w.viewport.find_world_3d() == cam.get_world_3d(), "%s sees the same world" % w.name)
		var before := c.global_position
		var offset_before := c.frustum_offset
		w.peek_from(w.eye_for(cam) + cam.global_basis.x * 1.5)
		check(c.global_position.distance_to(before) > 1.0 and c.frustum_offset.distance_to(offset_before) > 1.0,
				"%s: moving the eye sideways swings the view (peepshow)" % w.name)
		var near_after := c.global_transform * Vector3(c.frustum_offset.x, c.frustum_offset.y, -c.near)
		check(near_after.distance_to(glass_out) < 0.01, "%s: the glass stays put as the eye moves" % w.name)
		w.peek_from(w.global_position + w.global_basis.z * 0.01)
		check(c.near >= w.min_eye - 0.001, "%s: the eye never gets nearer the glass than %.1f m" % [w.name, w.min_eye])
		w.peek_from(w.eye_for(cam))
	var upstairs := windows.filter(func(w: InteriorWindow) -> bool: return w.view_height > 3.0)
	check(upstairs.size() == 1, "one is an upstairs window")
	check(absf(angle_difference(player.facing_yaw, atan2(out.x, out.z))) < 0.2, "facing into the room")
	await process_frame
	var cut := []
	for wall: CSGBox3D in room.get_node("Walls").get_children():
		var w := wall.global_position - room.global_position
		var toward := Vector2(w.x, w.z).normalized().dot(Vector2(cam.global_basis.z.x, cam.global_basis.z.z).normalized()) > 0.2
		check(room.is_cut(wall) == toward, "%s wall %s" % [wall.name, "cut away (faces the camera)" if toward else "drawn"])
		for win: InteriorWindow in wall.find_children("*", "InteriorWindow", true, false):
			check(win.is_rendering() != toward and win.visible != toward, "its window %s" % ("hidden and not rendering" if toward else "shown and rendering"))
		if toward: cut.append(wall.name)
	check(cut.size() == 2, "two walls cut at the corner view (%s)" % ", ".join(cut))
	for i in 10: await physics_frame

	print("Walls hold")
	var start := player.global_position
	await _steer(Vector3(-1, 0, 0), 180)
	check(player.global_position.x > room.global_position.x - 3.0, "the west wall stops him (%.2f m in)" % (player.global_position.x - room.global_position.x + 3.0))
	await _steer(Vector3(0, 0, -1), 180)
	check(player.global_position.z > room.global_position.z - 3.0, "the north wall stops him")
	check(transit.inside == room, "still inside after bumping about")

	print("Coming out")
	player.teleport(start)
	await _steer(Vector3(0, 0, 1), 150)
	check(transit.inside == null, "walking out over the doormat leaves")
	var d := player.global_position - door.global_position
	check(d.dot(out) > 0.5 and absf(d.dot(side)) < 0.3, "back outside in front of the door (%.2f m out)" % d.dot(out))
	check(absf(angle_difference(player.facing_yaw, atan2(-out.x, -out.z))) < 0.2, "facing away from the house")
	check(cam.environment == null, "the camera back on the world's environment")
	check(cam.world_curve_enabled and sun.light_cull_mask & InteriorTransit.INDOOR_LAYER, "the globe and the sun's full reach are back")
	check(player.visual.find_children("*", "GeometryInstance3D", true, false).all(func(g: GeometryInstance3D) -> bool: return g.layers != InteriorTransit.INDOOR_LAYER), "the player is back on the world's layers")
	await process_frame
	check(sun.layers == 1 and sun.get_parent().get_node_or_null(NodePath(sun.name + "ForWindows")) == null, "the sun is back on its layer, its copy gone")
	for i in 60: await physics_frame
	check(transit.inside == null, "standing there doesn't go straight back in")
	check(not is_instance_valid(room), "the room is freed")
	_finish()


func tree_transit() -> InteriorTransit:
	return get_first_node_in_group(InteriorTransit.GROUP) as InteriorTransit


func _steer(dir: Vector3, frames: int) -> void:
	for i in frames:
		player.move_direction = dir if not player.frozen else Vector3.ZERO
		await physics_frame
	player.move_direction = Vector3.ZERO
	for i in 40: await physics_frame


func _finish() -> void:
	print("Interiors: %d failing" % failures)
	quit(1 if failures else 0)
