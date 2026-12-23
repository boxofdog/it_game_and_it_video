extends SceneTree
## Run with --headless --fixed-fps 60 -s res://tests/test_structures.gd.
## Structure placement from the map overlook: the camera flies up, higher and
## more nearly top-down, the Imp hidden; it pans and tilts (springing back);
## the test pond's ghost shows through the ground; placing it cuts an oval
## hole in the terrain that the pond fills, saved with the world; then the
## view flies back down to the Imp.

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
	placer.follow_mouse = false
	menu.set_camera_drift(false)
	menu.teleport(Vector2i(27, 21))
	for i in 30: await physics_frame
	check(cam != null, "the game camera is an IsoCamera")
	check(InputMap.has_action("camera_tilt_up") and InputMap.has_action("camera_tilt_down"), "there are tilt actions")
	var normal_pitch := cam.current_pitch()
	var normal_size := cam.size
	var stood := player.global_position

	print("Up into the overlook")
	check(placer.begin("test_pond"), "begins placing the test pond")
	check(placer.overlook and cam.overlook, "as a structure, from the map overlook")
	check(not player.visible, "the Imp is hidden")
	var showing := player.find_children("*", "VisualInstance3D", true, false).filter(func(n): return n.is_visible_in_tree())
	check(showing.is_empty(), "every bit of him, smoke hair too (%s)" % ", ".join(showing.map(func(n): return n.name)))
	check(player.frozen, "and stays put")
	for i in 5: await process_frame
	check(cam.overlook_weight > 0.0 and cam.overlook_weight < 1.0, "the view flies up rather than cutting (%.2f of the way)" % cam.overlook_weight)
	for i in 60: await process_frame
	check(is_equal_approx(cam.overlook_weight, 1.0), "and gets there")
	check(cam.size > normal_size * 2.0, "further from the ground: %.0f m of map on screen (was %.0f)" % [cam.size, normal_size])
	check(cam.current_pitch() < normal_pitch - 25.0 and cam.current_pitch() > -80.0,
		"more nearly top-down but still a little isometric (%.0f°, was %.0f°)" % [cam.current_pitch(), normal_pitch])
	check(player.visual.channel_target == null, "no powers: the Imp isn't moving it")

	print("The pond's ghost")
	var gm := (placer.ghost.get_child(0) as MeshInstance3D).material_override as ShaderMaterial
	check(gm.shader.resource_path.ends_with("placement_ghost.gdshader"), "uses the placement ghost shader")
	var tint: Color = gm.get_shader_parameter("tint")
	check(tint.a < 0.6 and tint.b > tint.g, "the same see-through purple")
	check(gm.get_shader_parameter("ground_rim") == 1.0, "outlined where it meets the ground")
	var low := INF
	for mi: MeshInstance3D in placer.ghost.get_children():
		low = minf(low, (mi.transform * mi.get_aabb()).position.y)
	check(low < -0.5, "sunk into the ground (%.2f m deep)" % -low)

	print("Tilting")
	Input.action_press("camera_tilt_up")
	for i in 20: await process_frame
	var tilted := cam.current_pitch()
	check(tilted > cam.overlook_pitch + 10.0, "tilts while held (%.0f°)" % tilted)
	for i in 60: await process_frame
	check(cam.current_pitch() <= cam.overlook_pitch + cam.tilt_range + 0.1, "only so far (%.0f°)" % cam.current_pitch())
	Input.action_release("camera_tilt_up")
	for i in 60: await process_frame
	check(absf(cam.current_pitch() - cam.overlook_pitch) < 1.0, "and springs back when let go (%.1f°)" % cam.current_pitch())
	Input.action_press("camera_tilt_down")
	for i in 20: await process_frame
	check(cam.current_pitch() < cam.overlook_pitch - 10.0, "the other way too (%.0f°)" % cam.current_pitch())
	Input.action_release("camera_tilt_down")
	for i in 60: await process_frame
	check(absf(cam.current_pitch() - cam.overlook_pitch) < 1.0, "back again")

	print("Panning")
	var focus := cam.overlook_focus
	Input.action_press("move_right")
	for i in 30: await process_frame
	Input.action_release("move_right")
	check(cam.overlook_focus.distance_to(focus) > 3.0, "the movement controls pan the view (%.1f m)" % cam.overlook_focus.distance_to(focus))
	check(player.global_position.distance_to(stood) < 0.02, "while the Imp stays where he was")
	Input.action_press("move_left")
	for i in 400: await process_frame
	Input.action_release("move_left")
	var edge := grid.cell_to_world(Vector2i.ZERO)
	check(cam.overlook_focus.x >= edge.x - 0.01 and cam.overlook_focus.z >= edge.z - 0.01 and cam.overlook_focus.z <= grid.cell_to_world(Vector2i(0, grid.depth - 1)).z + 0.01,
		"but not off the map")

	print("Where it goes")
	# Somewhere open, out past the Imp's 8 m reach, clear of trees around it
	# (so the cursor's ray lands on the ground).
	var far_cell := Vector2i(-1, -1)
	for x in range(5, grid.width - 5):
		for z in range(5, grid.depth - 5):
			var c := Vector2i(x, z)
			var d := grid.cell_to_world(c).distance_to(stood)
			if d < 10.0 or d > 14.0 or not grid.objects.can_place(grid, "test_pond", c - Vector2i.ONE, 0):
				continue
			if grid.objects.can_place(grid, "test_pond", c, 0) and grid.objects.can_place(grid, "test_pond", c + Vector2i(0, 1), 0):
				far_cell = c
				break
		if far_cell.x >= 0:
			break
	check(far_cell.x >= 0, "(found open ground out of his reach: %s)" % far_cell)
	placer.aim_at_world(grid.cell_to_world(far_cell))
	check(placer.valid, "no reach limit from up here (%.0f m from the Imp)" % grid.cell_to_world(far_cell).distance_to(stood))
	placer.aim_at_screen(cam, cam.unproject_position(cam.bend(grid.cell_to_world(far_cell))))
	check(placer.cell == far_cell, "the cursor aims through the overlook camera (%s)" % placer.cell)
	var modes := root.get_node(^"/root/InputMode")
	modes.set_pad(true)
	Input.action_press(&"move_right")
	for i in 30: await process_frame
	Input.action_release(&"move_right")
	for i in 10: await process_frame
	var middle := cam.get_viewport().get_visible_rect().get_center()
	var ghost_at := cam.unproject_position(cam.bend(placer.target))
	check(ghost_at.distance_to(middle) < 0.08 * middle.y * 2.0, "on a gamepad it stays in the middle of the view as that pans (%.0f px off)" % ghost_at.distance_to(middle))
	modes.set_pad(false)
	placer.aim_at_world(grid.cell_to_world(Vector2i(32, 32)))
	var lake_ok := placer.valid
	check(not lake_ok or grid.get_kind(Vector2i(32, 32)) == WorldGrid.Kind.GRASS, "not where the ground won't take it")
	var villager := main.find_child("TestVillager", true, false) as Node3D
	if villager:
		var vc := grid.world_to_cell(villager.global_position)
		placer.aim_at_world(grid.cell_to_world(vc))
		check(not placer.valid, "nor on top of a villager (%s)" % vc)

	print("Setting it down")
	placer.aim_at_world(grid.cell_to_world(far_cell))
	for i in 10: await process_frame
	var id := placer.confirm()
	check(id != "", "click places it (%s)" % id)
	check(grid.objects.kind_of(id) == "test_pond", "as a test pond, in the world's objects")
	var pond := grid.objects.body(id) as TestPond
	check(pond != null, "solid")
	check(pond.water.position.y < -0.2, "its water wells up from the bed")
	for i in 3: await process_frame
	var spec: Dictionary = grid.objects.insets(grid)[0]
	var hole := _hole_ok(grid, spec)
	check(hole[0] == 0 and hole[1] > 0, "the terrain has an oval hole there (%d ground triangles over the water, %d round it)" % [hole[0], hole[1]])
	for i in 60: await process_frame
	check(absf(pond.water.position.y) < 0.01, "and fills to its level")
	check(not grid.is_walkable(far_cell) and not grid.is_walkable(far_cell + Vector2i(2, 1)), "its tiles are taken")
	var space := pond.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(pond.global_position + Vector3(-3.0, 0.5, 0.0), pond.global_position + Vector3(0.0, 0.5, 0.0))
	var hit := space.intersect_ray(ray)
	check(not hit.is_empty() and hit.collider == pond, "nobody walks into it (an invisible wall round it)")

	print("Back down")
	check(not placer.is_placing() and not cam.overlook, "the overlook ends")
	check(player.visible and not player.frozen, "the Imp is back")
	check((player.get_node("VoidHead/SmokeHair") as Node3D).is_visible_in_tree(), "smoke hair and all")
	for i in 90: await process_frame
	check(cam.overlook_weight == 0.0 and absf(cam.current_pitch() - normal_pitch) < 0.5 and absf(cam.size - normal_size) < 0.01, "the view is back down on him")

	print("Over the Imp")
	var at := Vector2i(-1, -1)
	for x in range(8, grid.width - 8):
		for z in range(8, grid.depth - 8):
			var c := Vector2i(x, z)
			if grid.objects.can_place(grid, "test_pond", c - Vector2i(1, 0), 0) and grid.objects.can_place(grid, "test_pond", c - Vector2i(1, 3), 0):
				at = c
				break
		if at.x >= 0:
			break
	menu.teleport(at)
	for i in 30: await physics_frame
	at = grid.world_to_cell(player.global_position)
	check(placer.begin("test_pond"), "begins another")
	placer.aim_at_world(grid.cell_to_world(at - Vector2i(1, 0)))
	check(placer.valid, "it can go over where the hidden Imp stands")
	var over := placer.confirm()
	check(over != "", "placed")
	var now := grid.world_to_cell(player.global_position)
	var area := grid.objects.footprint("test_pond", at - Vector2i(1, 0), 0)
	check(not area.has_point(now) and grid.is_walkable(now), "he steps aside, out of it (%s → %s)" % [at, now])
	placer.cancel()
	grid.objects.remove(over)

	print("Cancel")
	check(placer.begin("test_pond"), "begins again")
	for i in 30: await process_frame
	var count := grid.objects.ids().size()
	placer.cancel()
	check(grid.objects.ids().size() == count and not cam.overlook and player.visible, "cancelling places nothing and flies back down")

	print("Saved")
	var data := grid.objects.to_dict()
	grid.objects.clear()
	for i in 3: await process_frame
	check(_hole_ok(grid, spec)[0] > 0, "removing it fills the hole back in (%d ground triangles over where the water was)" % _hole_ok(grid, spec)[0])
	check(grid.objects.read_records(grid, data), "the saved records load")
	grid.objects.spawn_all(grid)
	for i in 3: await process_frame
	var again := grid.objects.body(id) as TestPond
	check(again != null and _hole_ok(grid, spec)[0] == 0 and _hole_ok(grid, spec)[1] > 0, "and the pond comes back, hole and all")

	print("Shooing a villager off the site")
	var villager_motor := main.find_child("TestVillager", true, false) as CharacterMotor
	var brain := villager_motor.get_node("Brain") as VillagerBrain
	var fresh := (load("res://scenes/characters/test_villager.tscn") as PackedScene).instantiate()
	check(fresh.get_node("Brain").mode == VillagerBrain.Mode.TESTING, "the test villager wanders about by default (Testing)")
	fresh.free()
	brain.set_mode(VillagerBrain.Mode.MOTIONLESS)  # held still, so the test knows where it is
	# Its own spawn tile is reserved, so stand it on open ground nearby, as
	# if it had wandered there.
	var start := grid.world_to_cell(villager_motor.global_position)
	var open := Vector2i(-1, -1)
	for r in range(2, 10):
		for x in range(-r, r + 1):
			for z in range(-r, r + 1):
				var c := start + Vector2i(x, z)
				if open.x < 0 and grid.objects.can_place(grid, "test_pond", c - Vector2i(1, 0), 0) \
						and grid.objects.can_place(grid, "test_pond", c - Vector2i(1, 3), 0) \
						and grid.objects.can_place(grid, "test_pond", c + Vector2i(3, 0), 0):
					open = c
	brain.home = grid.cell_to_world(open)
	brain.go_home()
	for i in 20: await physics_frame
	var vcell := grid.world_to_cell(villager_motor.global_position)
	var site := vcell - Vector2i(1, 0)
	check(grid.objects.can_place(grid, "test_pond", site, 0), "(the villager stands on otherwise open ground: %s)" % vcell)
	var vis := villager_motor.visual as GlbCharacterVisual
	var vfollow: FollowThrough = vis.find_children("*", "FollowThrough", true, false).front()
	check(vis.head_look.x > -10.0, "(before build mode it isn't looking up: %.0f°)" % vis.head_look.x)
	check(placer.begin("test_pond"), "begins placing")
	for i in 70: await physics_frame
	check(vis.head_look.x < -30.0, "in build mode it looks up at the high camera (%.0f° up)" % -vis.head_look.x)
	check(vfollow.eye_aim_error < deg_to_rad(12.0), "its eyes on the camera (%.1f° off)" % rad_to_deg(vfollow.eye_aim_error))
	var cam_facing := atan2(-cam.global_basis.z.x, -cam.global_basis.z.z)
	check(absf(angle_difference(villager_motor.facing_yaw, cam_facing)) < deg_to_rad(30.0),
		"stood still, it turns to face the camera (%.0f° off)" % rad_to_deg(absf(angle_difference(villager_motor.facing_yaw, cam_facing))))
	villager_motor.facing_yaw = cam_facing + PI * 0.8  # turned away, so the startle has to whip round
	placer.aim_at_world(grid.cell_to_world(site))
	await process_frame
	check(not placer.valid and placer.in_the_way.has(villager_motor), "it won't go on the villager, who's all that's in the way")
	var floor_y := villager_motor.global_position.y
	var shooed_ok := [false]  # (a lambda can't assign an outer local)
	placer.shooed.connect(func(v: Array) -> void: shooed_ok[0] = v.has(villager_motor), CONNECT_ONE_SHOT)
	vis.blinker._wait = 10.0  # no idle blink due (so any blink would be the startle's)
	while vis.blinker._t >= 0.0:  # nor one under way
		await physics_frame
	check(placer.confirm() == "" and placer.is_placing(), "clicking doesn't place it yet")
	check(shooed_ok[0] and brain.scurrying, "it shoos the villager")
	var highest := 0.0
	var sprinted := false
	var stretched := 0.0
	var frames := 0
	var blinks := vis.blinker.count
	var blinked_in_hop := false
	var facing_in_hop := PI
	var up_in_hop := 0.0
	var down_running := -90.0
	while (brain.scurrying or not placer.valid) and frames < 300:
		await physics_frame
		frames += 1
		highest = maxf(highest, villager_motor.global_position.y - floor_y)
		sprinted = sprinted or villager_motor.sprinting
		stretched = maxf(stretched, vis._stretch)
		if brain._hop_left > 0.0:
			up_in_hop = minf(up_in_hop, vis.head_look.x)
			facing_in_hop = absf(angle_difference(villager_motor.facing_yaw, cam_facing))
			blinked_in_hop = blinked_in_hop or vis.blinker.count != blinks or vis.blinker.amount > 0.05
		elif villager_motor.sprinting:
			down_running = maxf(down_running, vis.head_look.x)
	check(up_in_hop < -30.0, "startled, it stares up at the camera as it jumps (%.0f° up)" % -up_in_hop)
	check(not blinked_in_hop, "eyes wide open: no blink as it's startled")
	check(facing_in_hop < deg_to_rad(15.0), "having whipped round to face the camera from 144° away (%.0f° off by the end of the jump)" % rad_to_deg(facing_in_hop))
	check(down_running > -5.0, "then looks down to scurry off (%.0f°)" % down_running)
	check(highest > 0.12 and highest < 0.4, "it jumps a little, startled (%.2f m)" % highest)
	check(stretched > 0.03, "jolting up with a stretch (%.0f%%)" % (stretched * 100.0))
	check(sprinted, "and scurries off at a sprint")
	var out := grid.world_to_cell(villager_motor.global_position)
	var area_s := grid.objects.footprint("test_pond", site, 0)
	check(not area_s.grow(1).has_point(out), "clear of the site (%s → %s) in %.1f s" % [vcell, out, frames / 60.0])
	check(placer.valid and placer.in_the_way.is_empty(), "the ghost turns back to purple once it's gone")
	for i in 10: await physics_frame
	check(vis.head_look.x < -30.0, "and once it's settled, looks back up (%.0f° up)" % -vis.head_look.x)
	var built := placer.confirm()
	check(built != "", "and the next click places it")
	for i in 10: await physics_frame
	check(vis.head_look.x > -10.0, "out of build mode, it stops looking up (%.0f°)" % vis.head_look.x)

	print("Wandering in build mode")
	brain.set_mode(VillagerBrain.Mode.TESTING)
	placer.begin("test_pond")
	for i in 70: await physics_frame
	brain.stroll_now()
	var from := villager_motor.global_position
	while not brain._walking:
		await physics_frame
	while brain._goal.distance_to(from) < 1.0:  # not to a spot at its own feet
		brain._goal = brain._pick_goal()
	var up_frames := 0
	for i in 90:
		await physics_frame
		if vis.head_look.x < -30.0:
			up_frames += 1
	check(villager_motor.global_position.distance_to(from) > 0.3, "it still wanders about (%.1f m)" % villager_motor.global_position.distance_to(from))
	check(up_frames > 80, "looking up at the camera as it goes (%d of 90 frames)" % up_frames)
	placer.cancel()
	brain.set_mode(VillagerBrain.Mode.MOTIONLESS)
	brain.return_in = 0.01
	for i in 3: await physics_frame
	check(not area_s.has_point(grid.world_to_cell(villager_motor.global_position)), "it doesn't pop back home into the pond (home is where it is now)")

	grid.objects.remove(built)
	print("A Static villager stands its ground")
	brain.set_mode(VillagerBrain.Mode.STATIC)
	brain.home = villager_motor.global_position
	brain.go_home()
	for i in 10: await physics_frame
	var scell := grid.world_to_cell(villager_motor.global_position)
	var site2 := scell - Vector2i(1, 0)
	if grid.objects.can_place(grid, "test_pond", site2, 0):
		placer.begin("test_pond")
		placer.aim_at_world(grid.cell_to_world(site2))
		await process_frame
		check(placer.confirm() == "" and not brain.scurrying, "Static: it won't budge, so nothing's placed")
		placer.cancel()
	else:
		check(false, "(no open ground round the Static villager: %s)" % scell)
	brain.set_mode(VillagerBrain.Mode.TESTING)

	print("Debug menu")
	menu.set_open(true)
	menu.place("test_pond")
	check(placer.is_placing() and placer.overlook and not menu.is_open(), "the menu's Test pond starts it from the overlook")
	placer.cancel()
	menu.clear_placed()
	check(placer.placed_ids().is_empty(), "Clear placed things clears ponds too")

	print("ALL PASSED" if failures == 0 else "%d FAILED" % failures)
	quit(failures)


## [ground triangles inside the pond's oval, ground triangles in its
## footprint round it]: the terrain's upward faces at ground level.
func _hole_ok(grid: WorldGrid, hole: Dictionary) -> Array:
	var mesh := (grid.get_children(true).filter(func(n): return n.name == "TerrainMesh").front() as MeshInstance3D).mesh
	var verts: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var inside := 0
	var around := 0
	var rect: Rect2 = hole.rect
	var c: Vector2 = hole.centre
	var r: Vector2 = hole.radii * 0.98
	for i in range(0, verts.size(), 3):
		var mid := (verts[i] + verts[i + 1] + verts[i + 2]) / 3.0
		if absf(mid.y - float(hole.height)) > 0.01:
			continue
		var p := Vector2(mid.x, mid.z)
		if not rect.grow(-0.001).has_point(p):
			continue
		var q := (p - c) / r
		if q.length() < 1.0:
			inside += 1
		else:
			around += 1
	return [inside, around]
