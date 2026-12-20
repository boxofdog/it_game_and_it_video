extends SceneTree
## godot --headless --fixed-fps 60 -s tests/test_reactions.gd
## Exercise the real player on a short strip of cliff, lake and wall.
var failures := 0
var events: Array[StringName] = []
var side := 0
var intrusion := -INF
var forward := INF
var spine_min := INF
var spine_max := -INF
var tuck := 0.0
var tip_back := 0.0
var swings := 0
var forward_lean := false
var hair_error := 0.0
var spin_frames := 0
var planted := 0.0
var lifted := INF


func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func _initialize() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i in 10: await physics_frame
	var player := main.find_child("Player", true, false) as CharacterMotor
	var ctrl := player.get_node("Controller")
	ctrl.process_mode = Node.PROCESS_MODE_DISABLED
	var grid := main.find_child("WorldGrid", true, false) as WorldGrid
	main.find_child("Props", true, false).queue_free()
	grid._resize(24, 24)
	for z in range(12, 24):
		for x in 24:
			var cell := Vector2i(x, z)
			if x < 8:
				grid.set_level(cell, -1)
			elif x >= 16:
				grid.set_kind(cell, WorldGrid.Kind.LAKE)
				grid.set_lake_depth(cell, minf(0.84, 0.3 + (z - 12) * 0.2))
	grid.rebuild()
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.4, 2, 10)
	shape.shape = box
	wall.add_child(shape)
	player.get_parent().add_child(wall)
	player.motion.connect(func(e): events.append(e))
	var visual := player.visual as GlbCharacterVisual
	var sk := visual.guard.get_skeleton()
	sk.skeleton_updated.connect(_measure.bind(sk, visual, player.get_node("VoidHead")))
	# Scenery built from CSG (the test wall, the house) braces him too.
	var csg := CSGBox3D.new()
	csg.use_collision = true
	csg.size = box.size
	player.get_parent().add_child(csg)
	for side_wall: Node3D in [csg, wall]:
		for sign_x in [1, -1]:
			side_wall.position = Vector3(sign_x * 0.2, 1, 0)
			(wall if side_wall == csg else csg).position = Vector3(0, -50, 0)  # out of the way
			player.teleport(Vector3(-sign_x * 1.0, 0.02, -2))
			player.facing_yaw = PI
			for i in 20: await physics_frame
			player.move_direction = Vector3(sign_x * 0.7, 0, 1).normalized()
			for i in 45: await physics_frame
			side = sign_x
			intrusion = -INF
			forward = INF
			for i in 30: await physics_frame
			player.move_direction = Vector3.BACK
			for i in 30: await physics_frame
			check(intrusion <= 0.002 and forward > 0.12 and intrusion > -0.09,
				"%s side %d fist clearance %.3f, forward %.3f" % [side_wall.get_class(), side, -intrusion, forward])
			side = 0
			player.move_direction = Vector3.ZERO
			for i in 25: await physics_frame
	check(not events.has(&"bump"), "side contact never bonks")
	player.teleport(Vector3(-3, 0.02, -2))
	player.facing_yaw = -PI / 2
	for i in 25: await physics_frame
	check(visual._balance._pressure == [0.0, 0.0], "releases both shoulders")
	player.sprinting = true
	player.move_direction = Vector3.RIGHT
	for i in 110: await physics_frame
	check(events.count(&"bump") == 1, "one bonk while held against wall")
	for x in [-6, 6]:
		player.move_direction = Vector3.ZERO
		player.teleport(Vector3(x, 0.02, -2))
		player.facing_yaw = PI
		for i in 25: await physics_frame
		player.sprinting = x < 0
		player.move_direction = Vector3.BACK
		var peak := 0.0
		var nearest := INF
		for i in (125 if x < 0 else 190):
			if x < 0 and i == 42:
				player.move_direction = Vector3.ZERO
			await physics_frame
			peak = maxf(peak, visual._balance.balance_weight())
			nearest = minf(nearest, -visual.global_position.z)
		if x < 0:
			# The barrier stops his middle his breadth short of the lip; the
			# step lands the teeter's gap short of it, whatever his size.
			var blocked := player.position.z <= 0.001 - player.breadth()
			check(absf(nearest - visual.teeter_gap) < 0.03 and blocked,
				"ledge step leaves %.3f m to lip with capsule still blocked" % nearest)
			check(is_zero_approx(visual.position.z), "step settles back over capsule")
			check(spine_min < -0.02 and spine_max > 0.02,
				"neck swings behind and ahead of hips in rig space (%.3f to %.3f m)" % [spine_min, spine_max])
			check(events.count(&"teeter") == 1 and peak > 0.95 and visual._balance.teeter == 0, "teeters once and settles")
			player.sprinting = false
			player.move_direction = Vector3.BACK
			for i in 45: await physics_frame
			player.move_direction = Vector3.ZERO
			spine_min = INF
			spine_max = -INF
			var low := INF
			var high := -INF
			swings = 0
			forward_lean = false
			for i in 420:
				await physics_frame
				low = minf(low, visual.scale.y)
				high = maxf(high, visual.scale.y)
			check(low > 0.99 and high < 1.01, "steady body scale (%.3f to %.3f)" % [low, high])
			check(tuck > 12.0 and tip_back > 12.0, "head tucks %.1f and tips back %.1f degrees relative to chest" % [tuck, tip_back])
			check(swings >= 5 and swings <= 7, "slow balance (%d half swings in 7 seconds)" % swings)
			check(player.ledge_direction != Vector3.ZERO and absf(visual.global_position.z + visual.perch_gap) < 0.03 \
					and player.position.z <= 0.001 - player.breadth(),
				"pushing in holds the closer stance after letting go")
			check(spine_max - spine_min > 0.27 and not visual.is_playing_action(), "keeps wobbling through idle")
			check(lifted > 0.07 and planted < 0.07, "one foot up %.3f, planted foot %.3f" % [lifted, planted])
			player.move_direction = Vector3.FORWARD
			for i in 25: await physics_frame
			check(spin_frames >= 12 and visual.current == &"walk" and not events.has(&"scramble"),
				"balances into a left-peg pivot, then walks")
			check(hair_error < 0.001, "smoke roots follow the turning head (worst error %.4f m)" % hair_error)
			check(player.ledge_direction == Vector3.ZERO and visual._balance.teeter == 0 and is_zero_approx(visual.position.z),
				"moving off the lip ends the wobble")
			player.move_direction = Vector3.BACK
			for i in 70: await physics_frame
			check(player.ledge_direction != Vector3.ZERO and visual._balance.perch == 1.0,
				"continuous approach also reaches the one-leg balance")
		else:
			check(visual._balance.depth > 0.7 and player.ledge_direction == Vector3.ZERO and events.count(&"teeter") == 2, "deep wade without a false drop")
	player.move_direction = Vector3.ZERO
	player.teleport(Vector3(5, 0.02, -3))
	for i in 25: await physics_frame
	check(visual._balance.depth == 0.0, "dry pose restored")
	var eyes := player.global_position + Vector3.UP * 0.9
	var ahead := Basis(Vector3.UP, player.facing_yaw) * Vector3.FORWARD
	var point := eyes + ahead * 2.0 + Vector3.RIGHT
	check(point.is_equal_approx(ctrl._cursor_target(eyes, point, 1.0)), "unobstructed target retained")
	for distance in [1.0, 15.0]:
		var last := 180.0
		var monotonic := true
		for degrees in range(135, 181):
			var target: Vector3 = eyes + ahead.rotated(Vector3.UP, deg_to_rad(degrees)) * distance
			var aim: Vector3 = ctrl._cursor_target(eyes, target, 1.0) - eyes
			var angle := rad_to_deg(aim.angle_to(ahead))
			monotonic = monotonic and angle <= last + 0.1
			last = angle
		check(monotonic and last < 0.1, "rear cursor eases to neutral at %.0f m" % distance)
	var cam := player.get_viewport().get_camera_3d() as IsoCamera
	for yaw in [0.0, 45.0, 90.0]:
		cam._yaw = deg_to_rad(yaw)
		cam.snap_to_target()
		var at := cam.unproject_position(player.global_position + Vector3(1.2, 0, 1.5))
		ctrl._track_cursor(cam, at)
		check(visual.head_look.y > 20.0, "cursor stays on the same side at camera yaw %.0f" % yaw)
	ctrl._track_cursor(cam, Vector2(-10, -10))
	check(visual._look_point == null, "cursor outside viewport clears target")
	visual.look_at_point(point)
	ctrl.mouse_look = false
	check(visual._look_point == null and not "mouse look" in main.get_node("UI/Scaled/ControlsHint").text, "disable clears target and hint")
	Input.action_press("look_right")
	ctrl._update_look(cam, 0.0)
	check(visual._look_point is Vector3, "right stick works with mouse tracking off")
	Input.action_release("look_right")
	ctrl.mouse_look = true
	check("mouse look" in main.get_node("UI/Scaled/ControlsHint").text, "enable restores hint")
	# A cursor left alone, or taken off the window, stops being followed.
	ctrl._cursor_still = 0.0
	ctrl._mouse_inside = true
	var moved := InputEventMouseMotion.new()
	moved.relative = Vector2(3, 0)
	ctrl._input(moved)
	var fresh: bool = ctrl._cursor_still < ctrl.cursor_idle_time and ctrl._mouse_inside
	ctrl.process_mode = Node.PROCESS_MODE_INHERIT  # its clock runs in its physics step
	for i in roundi(ctrl.cursor_idle_time * 60) + 5: await physics_frame
	ctrl.process_mode = Node.PROCESS_MODE_DISABLED
	check(fresh and ctrl._cursor_still >= ctrl.cursor_idle_time and not ctrl.cursor_active(), "a cursor left still %.0f s stops being followed" % ctrl.cursor_idle_time)
	ctrl._input(moved)
	check(ctrl._cursor_still < 0.1, "moving it picks it up again")
	ctrl.get_window().mouse_exited.emit()
	check(not ctrl.cursor_active(), "a cursor off the window isn't followed")
	ctrl.get_window().mouse_entered.emit()
	check(ctrl._mouse_inside, "and is again once it's back")
	quit(int(failures > 0))


func _measure(sk: Skeleton3D, visual: GlbCharacterVisual, smoke: VoidHead) -> void:
	if visual.current == &"pivot_l" and not smoke.strands.is_empty():
		spin_frames += 1
		var pose := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("head"))
		var centre := pose * Vector3(0, smoke.head_centre, 0)
		for k in smoke.strands.size():
			var root := centre + (pose.basis * smoke._roots[k]).normalized() * smoke.head_radius * 0.85
			hair_error = maxf(hair_error, root.distance_to(smoke.strands[k][0]))
	if visual._balance.balance_weight() > 0.8:
		var neck := sk.get_bone_global_pose(sk.find_bone("head")).origin
		var hips := sk.get_bone_global_pose(sk.find_bone("hips")).origin
		# Sample the final pose here, before Godot restores the base clip.
		var lean := neck.z - hips.z
		if absf(lean) > 0.09 and forward_lean != (lean > 0.0):
			forward_lean = lean > 0.0
			swings += 1
		if visual._balance.perch >= 1.0:
			var head := sk.find_bone("head")
			var chest := sk.find_bone("chest")
			var head_turn := sk.get_bone_global_pose(head).basis * sk.get_bone_global_rest(head).basis.inverse()
			var chest_turn := sk.get_bone_global_pose(chest).basis * sk.get_bone_global_rest(chest).basis.inverse()
			var pitch := rad_to_deg((chest_turn.inverse() * head_turn).orthonormalized().get_euler().x)
			if lean > 0.1:
				tuck = maxf(tuck, pitch)
			elif lean < -0.1:
				tip_back = maxf(tip_back, -pitch)
		spine_min = minf(spine_min, neck.z - hips.z)
		spine_max = maxf(spine_max, neck.z - hips.z)
	if visual._balance.perch >= 1.0:
		var left := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("foot.L")).origin
		var right := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("foot.R")).origin
		planted = maxf(planted, absf(left.y))
		lifted = minf(lifted, right.y)
	if side == 0:
		return
	var hand := sk.find_bone("hand.L" if side == 1 else "hand.R")
	var fist := sk.global_transform * sk.get_bone_global_pose(hand) * Vector3(0, 0.072, 0)
	intrusion = maxf(intrusion, side * fist.x + 0.08)
	forward = minf(forward, fist.z - sk.global_position.z)
