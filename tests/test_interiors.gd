extends SceneTree
## Run with --headless --fixed-fps 60 -s res://tests/test_interiors.gd.
## The action button at the range house's front door takes the player inside a
## room (walking into it doesn't), and walking out over the doormat brings them
## back out the same door. A wisp shot at the door splats on it, soaks in, comes
## out of the inside of the door, pours down it to the floor and he oozes up out
## of the pool. No abilities work in there, and their picker won't come up.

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
	var hint := main.get_node("UI/Scaled/ControlsHint") as Label
	player.teleport(front + out)
	player.facing_yaw = atan2(out.x, out.z)
	for i in 5: await physics_frame
	check(HouseDoor.at(player) == null and not "enter" in hint.text, "too far off to go in")
	player.teleport(front)
	await _steer(-out, 120)
	transit = tree_transit()
	check(transit == null or transit.inside == null, "walking into the door doesn't go inside")
	check("LMB/Space enter" in hint.text, "the hints offer to go in")
	player.facing_yaw = atan2(-out.x, -out.z)
	await _action()
	check(tree_transit() == null or not tree_transit().is_busy(), "nor does the action button with his back to it")
	player.facing_yaw = atan2(out.x, out.z)
	await _action()
	for i in 60: await physics_frame
	transit = tree_transit()
	check(transit != null and transit.inside != null and not player.frozen, "the action button at the door goes inside")
	if transit == null or transit.inside == null:
		_finish()
		return
	var room := transit.inside
	check(player.global_position.distance_to(room.global_position) < 4.0, "the player is in the room (%.1f m from its middle)" % player.global_position.distance_to(room.global_position))
	check(player.global_position.distance_to(door.global_position) > 100.0, "the room is far off the map")
	check(cam.environment == room.environment, "the camera takes the room's environment")
	check(not cam.world_curve_enabled, "the world is flat indoors (big flat faces don't sag)")
	check(not sun.visible, "the sun is off indoors")
	check(absf(angle_difference(player.facing_yaw, atan2(out.x, out.z))) < 0.2, "facing into the room")
	await process_frame
	var cut := []
	for wall: CSGBox3D in room.get_node("Walls").get_children():
		var w := wall.global_position - room.global_position
		var toward := Vector2(w.x, w.z).normalized().dot(Vector2(cam.global_basis.z.x, cam.global_basis.z.z).normalized()) > 0.2
		check(room.is_cut(wall) == toward, "%s wall %s" % [wall.name, "cut away (faces the camera)" if toward else "drawn"])
		if toward: cut.append(wall.name)
	check(cut.size() == 3 and "Door" in cut, "two walls cut at the corner view, the door with its own (%s)" % ", ".join(cut))
	check((room.get_node("DoorFrame/Lintel") as Node3D).is_visible_in_tree(), "its frame stays")
	for i in 10: await physics_frame

	print("No abilities indoors")
	var picker := main.find_child("AbilityPicker", true, false) as AbilityPicker
	var brain := villager.get_node("Brain") as VillagerBrain
	var home := villager.global_position
	brain.process_mode = Node.PROCESS_MODE_DISABLED  # (it'd stay home)
	villager.teleport(player.global_position + Vector3(1.2, 0.05, -1.0))
	for i in 5: await physics_frame
	check(player.hands.can_act() and player.is_on_floor() and player.global_position.distance_to(villager.global_position) < Abilities.REACH, "he's free to, with a villager in reach")
	var used := range(Abilities.count()).filter(func(i: int) -> bool: return Abilities.use(player, Abilities.id_of(i)))
	check(used.is_empty() and not brain.is_being_subjugated() and not (player.get_node("Stash") as VoidStash).busy, "none of them does anything")
	picker._last = 0
	await _key(KEY_G, true)
	var up := picker.is_open()
	await _key(KEY_G, false)
	check(not up and not picker.is_open() and not brain.is_being_subjugated(), "holding or tapping the ability button doesn't either")
	picker._last = -1
	check(not "abilities" in hint.text and "emote" in hint.text, "and the hints don't offer them")
	villager.teleport(home)
	brain.process_mode = Node.PROCESS_MODE_INHERIT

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
	check(cam.world_curve_enabled and sun.visible, "the globe and the sun are back")
	for i in 60: await physics_frame
	check(transit.inside == null, "standing there doesn't go straight back in")
	check(not is_instance_valid(room), "the room is freed")
	await _key(KEY_G, true)
	check(picker.is_open(), "the ability button's back")
	transit.enter(door, player)
	for i in 3: await process_frame
	check(not picker.is_open(), "their picker goes away if he goes in with it up")
	await _key(KEY_G, false)
	for i in 60: await physics_frame
	await _steer(Vector3(0, 0, 1), 150)
	check(transit.inside == null and "abilities" in hint.text, "and they're offered again outside")

	print("As a wisp")
	var stash := player.get_node("Stash") as VoidStash
	var b := stash.blanket
	for from: Array in [["from across the yard", 4.5, 0.0], ["at a slant", 3.0, 1.6], ["right at the door", 0.5, 0.0]]:
		player.teleport(door.global_position + out * from[1] + side * from[2] + Vector3.UP * 0.05)
		var to := door.global_position - player.global_position
		player.facing_yaw = atan2(-to.x, -to.z)
		for i in 10: await physics_frame
		check(Abilities.use(player, &"wisp") and b._door == door, "%s, off to the door" % from[0])
		var phases := []
		var biggest := 0.0
		var last := Vector3.INF
		var pooled := false
		var pour := PackedFloat32Array()  # how far down and along the pool is
		var formed_at := Vector3.INF
		for i in 300:
			await process_frame
			if phases.is_empty() or phases[-1] != b.phase:
				phases.append(b.phase)
			if b.phase == VoidBlanket.Phase.SHOOT:
				if last != Vector3.INF:
					biggest = maxf(biggest, b._was_at.distance_to(last))
				last = b._was_at
			if b.phase == VoidBlanket.Phase.POOL:
				pooled = pooled or (transit.inside != null and not player.visual.visible and b._mesh.visible)
				pour.append(b._mats[0].get_shader_parameter("poured"))
			if b.phase == VoidBlanket.Phase.FORM and formed_at == Vector3.INF:
				formed_at = player.global_position
			if b.phase == VoidBlanket.Phase.POPPED:
				break
		var P := VoidBlanket.Phase
		var hit := b._path.sample_baked(b._path.get_baked_length()).distance_to(door.front())
		check(phases == [P.MELT, P.CURL, P.SHOOT, P.SOAK, P.POOL, P.FORM, P.POPPED], "melts, shoots, soaks in, seeps through and oozes out")
		check(hit < 0.15 and biggest < 0.4, "onto the door itself (%.2f m from its middle, %.2f m a frame at most)" % [hit, biggest])
		check(pooled and transit.inside != null, "a pool in the room before he's himself")
		if transit.inside == null:
			break
		var entry := transit.inside.entry_transform()
		var threshold := transit.inside.threshold_transform().origin
		var falling := range(1, pour.size()).all(func(k: int) -> bool: return pour[k] >= pour[k - 1])
		check(b._mats[0].get_shader_parameter("over").distance_to(threshold) < 0.01 and is_equal_approx(pour[0], -0.75) and falling, "it comes out of the middle of the inside of the door and runs down it (from %.2f m)" % -pour[0])
		check(absf(pour[-1] - threshold.distance_to(entry.origin)) < 0.1, "and out over the mat (%.2f m)" % pour[-1])
		check(formed_at.distance_to(entry.origin) < 0.05 and player.global_position.distance_to(entry.origin) < 0.1, "he comes up out of it where anyone comes in")
		check(player.visual.visible and not b._mesh.visible and not player.frozen and player.collision_layer != 0 and player.is_physics_processing(), "himself again, free to move")
		check(absf(angle_difference(player.facing_yaw, atan2(entry.basis.z.x, entry.basis.z.z))) < 0.2, "facing into the room")
		for i in 60: await physics_frame
		check(not stash.busy and not transit.is_busy(), "all done")
		await _steer(Vector3(0, 0, 1), 150)
		check(transit.inside == null, "and out he walks")
	player.teleport(door.global_position + side * 2.0 + out * 3.0 + Vector3.UP * 0.05)
	check(HouseDoor.in_line(player, -out, 6.0) == null, "aimed past the door, it's no way in")
	check(HouseDoor.in_line(player, out, 6.0) == null, "nor facing away")
	player.teleport(door.global_position + out * 8.0 + Vector3.UP * 0.05)
	check(HouseDoor.in_line(player, -out, 6.0) == null, "nor from too far off")
	villager.get_node("Brain").process_mode = Node.PROCESS_MODE_DISABLED  # (it'd stay home)
	villager.teleport(door.global_position + out * 1.5 + Vector3.UP * 0.05)
	player.teleport(door.global_position + out * 4.0 + Vector3.UP * 0.05)
	for i in 3: await physics_frame
	check(HouseDoor.in_line(player, -out, 6.0) == null, "nor with someone in the way")
	_finish()


func tree_transit() -> InteriorTransit:
	return get_first_node_in_group(InteriorTransit.GROUP) as InteriorTransit


func _steer(dir: Vector3, frames: int) -> void:
	for i in frames:
		player.move_direction = dir if not player.frozen else Vector3.ZERO
		await physics_frame
	player.move_direction = Vector3.ZERO
	for i in 40: await physics_frame


## Press and let go of the action button (his controller listening just then).
func _action() -> void:
	var controller := player.get_node("Controller")
	controller.process_mode = Node.PROCESS_MODE_INHERIT
	for down: bool in [true, false]:
		await _key(KEY_SPACE, down)
	controller.process_mode = Node.PROCESS_MODE_DISABLED


## Sent from a process frame (one sent from a physics frame lands a frame
## later), then given two frames to take.
func _key(code: Key, down: bool) -> void:
	await process_frame
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	for i in 2: await process_frame


func _finish() -> void:
	print("Interiors: %d failing" % failures)
	quit(1 if failures else 0)
