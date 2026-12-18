extends "res://tools/capture/capture_base.gd"
## The sprint turnaround (skid, pivot on one peg, scramble off) for the
## animation-audit skill. Cases: the Imp turning each way, the test villager
## turning each way, the Imp from a second camera angle (a quarter turn round)
## a double reversal (reversing again mid-scramble) and a keyboard gap (no
## direction for 6 frames between the keys). Each case saves its
## frames to <out>/<case>/ and prints one line per physics frame from the
## reversal on:
##   frame, phase, clip, peg drift (cm, the planted foot while pivoting,
##   from its third frame, once the pivot pose has blended in),
##   skin depth (cm below the ground, + means under it), head lead (degrees
##   the head is turned past the hips, toward the turn), biggest bone jump
##   (cm in one frame, in the body's own space: a pop shows here).
## Inputs go straight to the motor (move_direction, sprinting), so every run
## is the same.

const FloorProbe := preload("res://tools/skinned_floor.gd")

var _lowest := INF
var _base_yaw := 0.0


func run() -> void:
	_base_yaw = cam._yaw_goal
	player.get_node("Controller").process_mode = Node.PROCESS_MODE_DISABLED
	var villager := still_villager()
	var spawn := player.global_position
	var base := out_dir
	var only := OS.get_cmdline_user_args().slice(1)  # optional case names
	# Sprint left across the default view; the second angle turns the camera
	# a quarter round and keeps this line, so the turn is seen side on.
	var left := -cam.global_basis.x.slide(Vector3.UP).normalized()
	for c in [["imp_left", player, 1.0, 0.0, false], ["imp_right", player, -1.0, 0.0, false],
			["villager_left", villager, 1.0, 0.0, false], ["villager_right", villager, -1.0, 0.0, false],
			["imp_left_angle2", player, 1.0, PI / 2.0, false], ["imp_double", player, 1.0, 0.0, true],
			["imp_gap", player, 1.0, 0.0, false, 6]]:
		if not only.is_empty() and c[0] not in only:
			continue
		out_dir = "%s/%s" % [base, c[0]]
		DirAccess.make_dir_recursive_absolute(out_dir)
		frame = 0
		await _turnaround(c[0], c[1], spawn, left, c[2], c[3], c[4], c[5] if c.size() > 5 else 0)
	out_dir = base


func _turnaround(label: String, who: CharacterMotor, spawn: Vector3, left: Vector3, side: float, cam_turn: float, again: bool, gap := 0) -> void:
	var other: CharacterMotor = player if who != player else get_first_node_in_group(&"villager_brain").get_parent()
	var aside := left.cross(Vector3.UP)  # off the sprint line, up the screen
	if aside.dot(cam.global_basis.z) > 0.0:
		aside = -aside
	other.teleport(spawn + aside * 5.0)
	await settle(10)  # clear of the spawn before the subject lands there
	who.teleport(spawn)
	who.move_direction = Vector3.ZERO
	who.sprinting = false
	cam.target = who
	cam._yaw = _base_yaw + cam_turn
	cam._yaw_goal = cam._yaw
	cam.snap_to_target()
	await settle(60)
	var ground := who.global_position.y
	if who.global_position.distance_to(spawn) > 0.3:
		push_warning("%s did not land on the spawn (on something?)" % label)
	var own := who.visual as GlbCharacterVisual
	var skel: Skeleton3D = own.find_children("*", "Skeleton3D", true, false).front()
	var probe := func() -> void: _lowest = minf(_lowest, FloorProbe.lowest(skel))
	skel.skeleton_updated.connect(probe)
	# Sprint for a second, then reverse with a slight lean so the turn has a
	# side (side +1 plays pivot_r, -1 pivot_l).
	who.sprinting = true
	who.move_direction = left
	await shoot(60)
	print("--- %s (sprinted %.1f m/s)" % [label, who.velocity.length()])
	if gap > 0:  # a keyboard's let-go before the next key
		who.move_direction = Vector3.ZERO
		await shoot(gap)
	who.move_direction = (-left).rotated(Vector3.UP, side * 0.12)
	var reversed_again := false
	var peg_start := Vector3.INF
	var pivot_frames := 0
	var last := {}
	var worst := {"drift": 0.0, "depth": -INF, "pop": 0.0, "lead_min": INF, "lead_max": -INF}
	for i in 75:
		_lowest = INF
		await process_frame
		await RenderingServer.frame_post_draw
		world.get_texture().get_image().save_png("%s/frame_%04d.png" % [out_dir, frame])
		frame += 1
		var phase := "pivot" if who.pivoting else "skid" if who.skidding else "run"
		# The peg: the foot on the inside of the turn, once blended in.
		var drift := 0.0
		if who.pivoting and own.current in [&"pivot_l", &"pivot_r"]:
			var foot := skel.find_bone("foot.R" if own.current == &"pivot_r" else "foot.L")
			var p := skel.global_transform * skel.get_bone_global_pose(foot).origin
			pivot_frames += 1
			if pivot_frames == 3:  # once blended into the pivot pose, as test_characters
				peg_start = p
			if peg_start != Vector3.INF:
				drift = Vector2(p.x - peg_start.x, p.z - peg_start.z).length()
		var depth := ground - _lowest if _lowest != INF else -INF
		# Head lead: head yaw past the hips', signed toward the turn.
		var hips := skel.get_bone_global_pose(skel.find_bone("hips")).basis
		var head := skel.get_bone_global_pose(skel.find_bone("head")).basis
		var lead := rad_to_deg(angle_difference(_yaw(hips), _yaw(head))) * -side
		# Biggest single-frame bone jump, in the skeleton's own space.
		var pop := 0.0
		var pop_bone := ""
		for b in skel.get_bone_count():
			var at := skel.get_bone_global_pose(b).origin * skel.global_basis.get_scale()
			if last.has(b) and (at - last[b]).length() > pop:
				pop = (at - last[b]).length()
				pop_bone = skel.get_bone_name(b)
			last[b] = at
		print("%3d %-6s %-8s peg %4.1f  depth %5.1f  lead %6.1f  pop %4.1f %s" % [i, phase, own.current, drift * 100, depth * 100, lead, pop * 100, pop_bone])
		if i > 0:
			worst.drift = maxf(worst.drift, drift)
			worst.depth = maxf(worst.depth, depth)
			worst.pop = maxf(worst.pop, pop)
		if who.pivoting:
			worst.lead_min = minf(worst.lead_min, lead)
			worst.lead_max = maxf(worst.lead_max, lead)
		if again and not reversed_again and phase == "run" and peg_start != Vector3.INF:
			reversed_again = true  # mid-scramble: back the way he came
			who.move_direction = left.rotated(Vector3.UP, side * 0.12)
			peg_start = Vector3.INF
			pivot_frames = 0
	print("=== %s: peg drift %.1f cm, deepest %.1f cm, head lead %.0f..%.0f deg while pivoting, worst pop %.1f cm" % [label, worst.drift * 100, worst.depth * 100, worst.lead_min, worst.lead_max, worst.pop * 100])
	who.move_direction = Vector3.ZERO
	who.sprinting = false
	skel.skeleton_updated.disconnect(probe)
	await settle(60)


func _yaw(b: Basis) -> float:
	var f := b * Vector3.FORWARD
	return atan2(-f.x, -f.z)
