extends SceneTree
## Run with --headless --fixed-fps 60 -s res://tests/test_placement.gd.
## The entity placer: a see-through ghost follows the (hidden) cursor, snapped
## to tiles, red where it can't go; the Imp is frozen, arms out toward it and
## trembling, eyes on it, turning on the spot; confirming places a solid world
## object (WorldObjects, so it's saved), cancelling leaves nothing. By a
## cliff, every tile in sight can be pointed at; on a gamepad the left stick
## slides the ghost, up and down the cliff too.

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i in 10: await physics_frame
	var placer: EntityPlacer = main.find_child("EntityPlacer", true, false)
	var player: CharacterMotor = main.find_child("Player", true, false)
	var grid: WorldGrid = main.find_child("WorldGrid", true, false)
	var menu: DebugMenu = main.find_child("DebugMenu", true, false)
	var cam := player.get_viewport().get_camera_3d() as IsoCamera
	var v := player.visual as GlbCharacterVisual
	var sk: Skeleton3D = v.find_children("*", "Skeleton3D", true, false).front()
	var follow: FollowThrough = sk.get_node("FollowThrough")
	var hands := [sk.find_bone("hand.L"), sk.find_bone("hand.R")]
	var arms := [sk.find_bone("upper_arm.L"), sk.find_bone("upper_arm.R")]
	var feet := [sk.find_bone("foot.L"), sk.find_bone("foot.R")]
	check(placer != null and not placer.is_placing(), "the placer is in the level, idle")
	check(InputMap.has_action("place_confirm") and InputMap.has_action("place_cancel"), "it has confirm and cancel actions")
	placer.follow_mouse = false
	menu.teleport(Vector2i(27, 21))
	for i in 30: await physics_frame
	# Bone poses as drawn (with FollowThrough's layers) exist only as the
	# skeleton updates, so sample them then.
	var pose := {}
	sk.skeleton_updated.connect(func() -> void:
		for b in hands + arms + feet:
			pose[b] = sk.global_transform * sk.get_bone_global_pose(b).origin)
	for i in 3: await process_frame
	var bone_at := func(b: int) -> Vector3: return pose[b]
	var rest_hand_y: float = (bone_at.call(hands[0]).y + bone_at.call(hands[1]).y) * 0.5

	print("Picking it up")
	check(placer.begin("test_cube"), "begins placing the test cube")
	check(not placer.begin("test_cube"), "not twice at once")
	check(player.frozen, "the Imp is frozen in place")
	check(placer.cursor_hidden, "the ghost takes the cursor's place (hidden)")
	check(placer.ghost != null and placer.ghost.get_child_count() > 0, "there's a ghost")
	var gm := (placer.ghost.get_child(0) as MeshInstance3D).material_override as ShaderMaterial
	var tint: Color = gm.get_shader_parameter("tint")
	check(gm != null and gm.shader.resource_path.ends_with("placement_ghost.gdshader"), "drawn with the see-through ghost shader")
	check(tint.a < 0.6 and tint.b > tint.g, "translucent purple")
	check(placer.ghost.find_children("*", "CollisionObject3D", true, false).is_empty(), "the ghost has nothing solid")

	# Aim through the camera at a tile two to the right of him.
	var spot := grid.cell_to_world(Vector2i(29, 21))
	placer.aim_at_screen(cam, cam.unproject_position(cam.bend(spot + Vector3(0.2, 0.0, -0.15))))
	check(placer.target.distance_to(spot) < 0.02, "aimed through the camera, it snaps to the tile centre on the ground (%s)" % placer.target)
	check(placer.valid, "and fits there")
	var stood := player.global_position
	Input.action_press(&"move_left")
	for i in 60: await process_frame
	Input.action_release(&"move_left")
	check(player.global_position.distance_to(stood) < 0.02, "steering doesn't move him (%.3f m)" % player.global_position.distance_to(stood))
	check(placer.ghost.global_position.distance_to(placer.target) < 0.02, "the ghost has glided there")

	print("Using his powers")
	check(v.channel > 0.99 and follow.reach > 0.99, "he's channelling it (%.2f)" % v.channel)
	var centre := placer.target + Vector3.UP * 0.4
	check(v.channel_target is Vector3 and (v.channel_target as Vector3).distance_to(centre) < 0.05, "holding the middle of the cube")
	var worst := 0.0
	var lowest := INF
	for k in 2:
		var shoulder: Vector3 = bone_at.call(arms[k])
		var hand: Vector3 = bone_at.call(hands[k])
		var flat := Vector2(hand.x - shoulder.x, hand.z - shoulder.z)
		var to := Vector2(centre.x - shoulder.x, centre.z - shoulder.z)
		worst = maxf(worst, rad_to_deg(absf(flat.angle_to(to))))
		lowest = minf(lowest, hand.y - shoulder.y)
	check(worst < 30.0, "both arms held out toward it (worst %.0f° off, seen from above)" % worst)
	check(lowest > -0.05, "held up, about shoulder height, to levitate it (%.2f m)" % lowest)
	var hand_y: float = (bone_at.call(hands[0]).y + bone_at.call(hands[1]).y) * 0.5
	check(hand_y > rest_hand_y + 0.1, "hands raised from hanging (%.2f m up)" % (hand_y - rest_hand_y))
	var lr: Vector3 = bone_at.call(hands[1]) - bone_at.call(hands[0])
	check(lr.length() > 0.25, "hands apart, framing it (%.2f m)" % lr.length())
	var path := []
	for i in 30:
		await process_frame
		path.append(bone_at.call(hands[0]))
	var mean := Vector3.ZERO
	for p in path: mean += p
	mean /= path.size()
	var spread := 0.0
	for p in path: spread = maxf(spread, (p - mean).length())
	check(spread > 0.006 and spread < 0.08, "his hands tremble with the strain (%.1f cm)" % (spread * 100.0))
	check(follow.look_target is Vector3 and (follow.look_target as Vector3).distance_to(centre) < 0.05, "his eyes are on it")
	check(follow.eye_aim_error < deg_to_rad(10.0), "and locked on (%.1f°)" % rad_to_deg(follow.eye_aim_error))
	check(v.blinker.squint > 0.3, "squinting with the effort (%.2f)" % v.blinker.squint)
	check(v._model.position.length() > 0.0005 and v._model.position.length() < 0.02, "his body shakes (%.1f cm)" % (v._model.position.length() * 100.0))
	var head: Node = player.get_node("VoidHead")
	check(head.channel_agitation > 0.0, "his hair is worked up")

	print("Turning to keep it in front")
	var behind := grid.cell_to_world(Vector2i(27, 23))  # down the screen
	var facing_before := player.facing_yaw
	var steps_before := placer.steps_taken
	placer.aim_at_world(behind)
	var to := behind - player.global_position
	var whole := absf(angle_difference(facing_before, atan2(-to.x, -to.z)))
	var pattering := 0
	var biggest_frame := 0.0
	var last_yaw := player.facing_yaw
	var low := [INF, INF]
	var high := [-INF, -INF]
	for i in 150:
		await process_frame
		if v.turn_steps.stepping:
			pattering += 1
		for k in 2:
			var y: float = bone_at.call(feet[k]).y
			low[k] = minf(low[k], y)
			high[k] = maxf(high[k], y)
		biggest_frame = maxf(biggest_frame, absf(angle_difference(last_yaw, player.facing_yaw)))
		last_yaw = player.facing_yaw
	var off := rad_to_deg(absf(angle_difference(player.facing_yaw, atan2(-to.x, -to.z))))
	check(off < 8.0 and absf(angle_difference(facing_before, player.facing_yaw)) > deg_to_rad(45.0), "he turns on the spot to face it (%.0f° off)" % off)
	check(player.global_position.distance_to(stood) < 0.02, "without stepping off it")
	var expected := ceili(whole / deg_to_rad(placer.step_angle) - 0.02)
	var steps := placer.steps_taken - steps_before
	check(steps >= expected and steps <= expected + 1, "in half-steps: %d for %.0f°, each %.0f° at most" % [steps, rad_to_deg(whole), placer.step_angle])
	check(pattering > 20, "his peg feet patter round (stepping for %d frames)" % pattering)
	var lifts: Array[float] = [high[0] - low[0], high[1] - low[1]]
	check(lifts.min() > 0.05, "each foot really picks up as he steps (left %.1f cm, right %.1f cm)" % [lifts[0] * 100.0, lifts[1] * 100.0])
	check(rad_to_deg(biggest_frame) < 8.0, "his body eases round with each step, never snapping (%.1f° a frame at most)" % rad_to_deg(biggest_frame))
	check(not v.turn_steps.stepping, "and settles once he's facing it")

	print("Where it can't go")
	placer.aim_at_world(player.global_position)
	check(not placer.valid, "not on top of the Imp")
	var villager := main.find_child("TestVillager", true, false) as Node3D
	placer.aim_at_world(villager.global_position)
	check(not placer.valid, "not on a villager")
	placer.aim_at_world(player.global_position + Vector3(placer.reach + 2.0, 0.0, 0.0))
	check(not placer.valid, "not out of his reach")
	for i in 3: await process_frame
	check((gm.get_shader_parameter("invalid") as float) > 0.5, "the ghost shows red")
	check(placer.confirm() == "" and placer.is_placing(), "confirming there does nothing; still holding it")

	print("Setting it down")
	placer.aim_at_world(spot)
	for i in 120: await process_frame  # round to face it, feet still again
	await _press(&"place_confirm")
	# Hands through the release: the rebound flings them up past where he
	# held them, then they drop, swing back behind their hang and settle.
	var held_up: float = pose[hands[0]].y - pose[arms[0]].y
	var fwd := Basis(Vector3.UP, player.facing_yaw) * Vector3.FORWARD
	var trace := []
	var squat := INF
	for i in 90:
		await process_frame
		var hl: Vector3 = bone_at.call(hands[0]) - bone_at.call(arms[0])
		trace.append([hl.y, hl.dot(fwd), follow.rebound])
		var placed_now := placer.placed_ids()
		if not placed_now.is_empty():
			squat = minf(squat, (grid.objects.body(placed_now[0]).get_node("Body") as Node3D).scale.y)
	var ids := placer.placed_ids()
	check(not placer.is_placing() and ids.size() == 1, "the confirm action places it")
	var id: String = ids[0]
	var cube := grid.objects.body(id)
	check(cube.global_position.distance_to(spot) < 0.02, "right where the ghost was")
	check(grid.objects.id_at(Vector2i(29, 21)) == id and grid.objects.kind_of(id) == "test_cube", "a test cube in the world's objects, holding its tile")
	check(not grid.is_walkable(Vector2i(29, 21)), "so nobody walks into its tile")
	var saved := WorldObjects.new()
	check(saved.read_records(grid, grid.objects.to_dict()) and saved.kind_of(id) == "test_cube", "and it's in the world's save records")
	check(not player.frozen and not placer.cursor_hidden, "the Imp is free and the cursor is back")
	check(placer.ghost == null, "the ghost is gone")
	var mesh := cube.find_children("*", "MeshInstance3D", true, false).front() as MeshInstance3D
	var mat := mesh.get_surface_override_material(0) as ShaderMaterial
	check(mat != null and mat.shader.resource_path.ends_with("world_curved.gdshader"), "solid: the world's own toon material")
	var body := cube.get_node("Body") as Node3D
	check(squat < 0.85, "it thunks down with a squash (%.2f)" % squat)
	check(absf(body.scale.y - 1.0) < 0.01, "and springs back")
	check(v.channel < 0.01 and follow.reach < 0.01, "he lowers his arms")
	var hit := player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 3.0, spot))
	check(not hit.is_empty() and hit.collider == cube and absf(hit.position.y - spot.y - 0.8) < 0.01, "it's solid, 0.8 m tall")

	var top_up := -INF
	var swung := INF
	var peak_rebound := 0.0
	for t in trace:
		peak_rebound = maxf(peak_rebound, t[2])
	for i in 20:
		top_up = maxf(top_up, trace[i][0])
	for i in range(10, 60):
		swung = minf(swung, trace[i][1])
	var rest_fwd: float = trace[89][1]
	check(peak_rebound > deg_to_rad(15.0), "letting go, his arms rebound (%.0f°)" % rad_to_deg(peak_rebound))
	check(top_up > held_up + 0.03, "flinging his hands up past where he held them (%.2f m)" % (top_up - held_up))
	check(swung < rest_fwd - 0.015, "then swinging back behind their hang (%.2f m)" % (rest_fwd - swung))
	check(absf(trace[89][2]) < deg_to_rad(3.0) and absf(bone_at.call(hands[0]).y - (pose[arms[0]].y + trace[89][0])) < 0.01, "and settling")

	print("Beside it")
	placer.begin("test_cube")
	var top := spot + Vector3(0.1, 0.8, 0.1)
	placer.aim_at_screen(cam, cam.unproject_position(cam.bend(top)))
	check(placer.cell == Vector2i(29, 21) and not placer.valid, "pointing at its top: that tile is taken")
	placer.aim_at_world(spot + Vector3(0.0, 0.4, 0.0), Vector3.RIGHT)
	check(placer.valid and placer.target.distance_to(grid.cell_to_world(Vector2i(30, 21))) < 0.02, "pointing at its side goes beside it")
	placer.confirm()
	check(placer.placed_ids().size() == 2, "a second cube beside the first")
	placer.begin("test_cube")
	placer.aim_at_world(grid.cell_to_world(Vector2i(28, 22)))

	print("Letting go")
	for i in 90: await process_frame  # the last placement's rebound dies down
	await _press(&"place_cancel")
	await process_frame
	check(not placer.is_placing() and placer.placed_ids().size() == 2, "cancel leaves nothing behind")
	check(not player.frozen and not placer.cursor_hidden, "and frees him")
	var calm := 0.0
	for i in 30:
		await process_frame
		calm = maxf(calm, absf(follow.rebound))
	check(calm < 1e-3, "his arms just ease down, no rebound: nothing was placed")

	print("By a cliff")
	root.size = Vector2i(1920, 1080)  # headless starts tiny and square
	for i in 3: await process_frame
	menu.clear_placed()
	var modes := root.get_node(^"/root/InputMode")
	var screen := cam.get_viewport().get_visible_rect()
	for stand: Vector2i in [Vector2i(35, 13), Vector2i(35, 15)]:  # up top at the edge, and at its foot
		var where := "from the top" if stand.y < 14 else "from the foot"
		menu.teleport(stand)
		for i in 60: await physics_frame
		placer.begin("test_cube")
		var missed: Array[Vector2i] = []
		var seen := 0
		for x in range(33, 42):  # clear of the ramps
			for z in range(9, 20):
				var tile := Vector2i(x, z)
				var at := cam.unproject_position(cam.bend(grid.cell_to_world(tile)))
				if screen.has_point(at):
					seen += 1
					if not placer.aim_at_screen(cam, at) or placer.cell != tile:
						missed.append(tile)
		check(seen > 60 and missed.is_empty(), "%s, pointing at any of the %d tiles in sight picks that tile (missed %s)" % [where, seen, missed])
		var edge := Vector2i(36, 13)
		placer.aim_at_screen(cam, cam.unproject_position(cam.bend(grid.cell_to_world(edge))))
		check(placer.cell == edge and placer.valid, "%s, it fits right on the top edge" % where)
		placer.aim_at_screen(cam, cam.unproject_position(cam.bend(grid.cell_to_world(edge) + Vector3(0.0, -0.6, 0.5))))
		check(placer.cell == Vector2i(36, 14) and placer.valid, "%s, pointing at the cliff's face puts it at the foot" % where)
		placer.cancel()

	print("On a gamepad")
	modes.set_pad(true)
	var home := player.global_position
	placer.begin("test_cube")
	for i in 5: await process_frame
	var began := placer.cell
	check(began == grid.world_to_cell(home + Basis(Vector3.UP, player.facing_yaw) * Vector3.FORWARD * 2.0), "it starts in front of him and stays till the stick moves")
	var right := Vector2(cam.global_basis.x.x, cam.global_basis.x.z).normalized()
	for push: Array in [[&"move_right", right], [&"move_left", -right], [&"move_forward", right.rotated(-PI / 2.0)], [&"move_back", right.rotated(PI / 2.0)]]:
		placer.aim_at_world(home)
		var from := Vector2(home.x, home.z)
		var jump := 0.0
		var stayed := true
		var last := placer.target
		Input.action_press(push[0])
		for i in 180:
			await process_frame
			jump = maxf(jump, Vector2(placer.target.x - last.x, placer.target.z - last.z).length())
			last = placer.target
			stayed = stayed and Vector2(last.x, last.z).distance_to(from) <= placer.reach and screen.has_point(cam.unproject_position(cam.bend(last))) \
					and screen.has_point(cam.unproject_position(cam.bend(last + Vector3.UP * 0.8)))
		Input.action_release(push[0])
		var went := Vector2(placer.target.x, placer.target.z) - from
		check(went.length() > 2.5 and absf(went.angle_to(push[1])) < deg_to_rad(20.0), "%s slides it that way along the screen (%.1f m)" % [push[0], went.length()])
		check(jump < 1.5 and stayed, "a tile at a time, in his reach and all on the screen (biggest step %.2f m)" % jump)
	check(player.global_position.distance_to(home) < 0.02, "without him moving")
	placer.aim_at_world(home + Vector3(right.x, 0.0, right.y) * 12.0)
	Input.action_press(&"move_left")
	for i in 90: await process_frame
	Input.action_release(&"move_left")
	check(placer.valid, "left out of reach by the mouse, the stick can still bring it back")
	placer.aim_at_world(grid.cell_to_world(Vector2i(37, 15)))
	var levels := {}
	Input.action_press(&"move_forward")
	for i in 60:
		await process_frame
		levels[grid.get_level(placer.cell)] = true
	Input.action_release(&"move_forward")
	check(levels.size() == 2 and is_equal_approx(placer.target.y, grid.cell_to_world(Vector2i(37, 13)).y), "and right up the cliff")
	placer.aim_at_world(grid.cell_to_world(Vector2i(36, 13)))
	for i in 60: await process_frame
	await _press(&"place_confirm")
	check(grid.objects.id_at(Vector2i(36, 13)) != "", "a cube set down on the top edge from below")
	modes.set_pad(false)
	menu.clear_placed()
	menu.teleport(Vector2i(27, 21))
	for i in 60: await physics_frame

	print("Busy")
	player.ragdoll.go_limp()
	await physics_frame
	check(not placer.begin("test_cube"), "not while he's limp")
	player.ragdoll.get_up(false)
	for i in 10: await physics_frame
	check(not placer.begin("block"), "not a kind without a scene to pick up")

	print("Debug menu")
	menu.set_open(true)
	menu.place("test_cube")
	check(not menu.is_open() and not paused and placer.is_placing(), "Test cube closes the menu and picks one up")
	menu.set_open(true)
	for i in 2: await process_frame
	check(not placer.cursor_hidden, "the cursor comes back for the menu")
	menu.set_open(false)
	for i in 2: await process_frame
	check(placer.cursor_hidden, "and hides again after")
	placer.cancel()
	menu.clear_placed()
	await process_frame
	check(placer.placed_ids().is_empty() and grid.is_walkable(Vector2i(29, 21)), "Clear test cubes clears them, freeing their tiles")

	print("ALL PASSED" if failures == 0 else "%d FAILED" % failures)
	quit(1 if failures else 0)


func _press(action: StringName) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	Input.parse_input_event(e)
	await process_frame
	e = e.duplicate()
	e.pressed = false
	Input.parse_input_event(e)
	await process_frame
