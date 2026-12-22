extends SceneTree
## Character foundation checks (TECH-01, CHAR-02, CHAR-04).
## Run: godot --headless --path . -s res://tests/test_characters.gd
## Exits non-zero on failure.

const HOOD := "res://scenes/characters/visuals/hooded_placeholder.tscn"
const CRITTER := "res://scenes/characters/visuals/critter_placeholder.tscn"
const RIG := "res://assets/models/test_rig/test_rig.glb"
const TEMPLATE := "res://assets/models/character_template/character_template.glb"
const HAT := "res://scenes/characters/parts/pointy_hat.tscn"
const VILLAGER := "res://assets/models/villager_template/villager_template.glb"

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var player: CharacterMotor = main.find_child("Player", true, false)
	for i in 30: await physics_frame

	print("Player uses the owner's character template")
	var own := player.visual as GlbCharacterVisual
	check(own != null and own.get_child(0).scene_file_path == TEMPLATE, "player.tscn loads character_template.glb")
	check(own.has_clip(&"idle") and own.has_clip(&"walk") and own.has_clip(&"run"), "template has idle/walk/run: %s" % [own.clips.keys()])
	var missing_points := CharacterVisual.ATTACH_POINTS.filter(func(p): return own.get_attachment(p) == null)
	check(missing_points.is_empty(), "template has every attachment point (missing: %s)" % [missing_points])
	var top := own.get_attachment(CharacterVisual.ATTACH_HEAD).global_position.y - player.global_position.y
	check(top > 1.0 and top < 1.4, "template is about 1.2 m tall (head top %.2f m)" % top)

	var spawn := player.global_position
	print("Planted feet stay planted (cadence follows speed)")
	# A planted foot must stay put for [min_frames] frames. His short legs touch
	# down only ~1/20 s at sprint speed (2 frames at 30 fps).
	for gait in [["walk", ["move_left"], 3], ["run", ["move_right", "sprint"], 2]]:
		player.teleport(player.global_position)
		var result: Dictionary = await _foot_slide(player, own, gait[1], gait[2])
		check(own.natural_speed.has(StringName(gait[0])), "%s stride measured: %.2f m/s at 1x" % [gait[0], own.natural_speed.get(StringName(gait[0]), 0.0)])
		check(result.clip == gait[0], "%s plays at full %s speed (%.2f m/s)" % [result.clip, gait[0], result.speed])
		check(result.segments >= 3 and result.max_slide < 0.02, "%s: planted foot slides at most %.1f cm over %d steps (%.1f steps/s)" % [gait[0], result.max_slide * 100, result.segments, result.steps_per_s])
	player.teleport(spawn)
	for i in 30: await physics_frame

	print("Transitions: start-off, hard stop, skid and turnaround")
	var dips := [false, false]  # squashed, then stretched
	Input.action_press("sprint")
	Input.action_press("move_left")
	var early_speed := 0.0
	for i in 40:
		await physics_frame
		if i == 19: early_speed = player.velocity.length()
		dips[0] = dips[0] or own.scale.y < 0.985
		dips[1] = dips[1] or (dips[0] and own.scale.y > 1.008)
	check(dips[0] and dips[1], "setting off dips, then stretches")
	check(early_speed > player.walk_speed and early_speed < player.sprint_speed * 0.8, "a sprint builds up rather than snapping to speed (%.1f m/s after 1/3 s)" % early_speed)
	Input.action_release("move_left")
	await physics_frame
	await physics_frame
	check(own.transition in [&"settle_l", &"settle_r"], "letting go of a short sprint settles, not the hard stop (%s)" % own.transition)
	for i in 30: await physics_frame
	player.teleport(spawn)  # each run starts back at the spawn, so they fit in the range
	for i in 10: await physics_frame
	Input.action_press("move_left")
	for i in 100: await physics_frame
	Input.action_release("move_left")
	await physics_frame
	await physics_frame
	check(own.transition == &"stop" and own.current == &"stop", "letting go of a long sprint plays the hard stop")
	for i in 60: await physics_frame
	check(own.current == &"idle" and absf(own.scale.y - 1.0) < 0.01, "the hard stop settles to idle, back to shape (%.3f)" % own.scale.y)
	player.teleport(spawn)
	for i in 10: await physics_frame
	Input.action_press("move_left")
	for i in 60: await physics_frame
	var yaw_before := player.facing_yaw
	Input.action_release("move_left")
	Input.action_press("move_right")
	await physics_frame
	await physics_frame
	check(player.skidding and own.current == &"skid", "reversing a sprint skids")
	check(is_equal_approx(player.facing_yaw, yaw_before), "facing is held through the skid")
	var pivot_clip: StringName = &""
	var peg_start := Vector3.INF
	var foot_drift := 0.0
	var pivot_speed := 0.0
	var previous_yaw := yaw_before
	var largest_step := 0.0
	var planted_turn := 0.0
	var on_one_peg := 0
	var scrambled := 0.0
	var skel: Skeleton3D = own.find_children("*", "Skeleton3D", true, false).front()
	for i in 60:
		await physics_frame
		if player.pivoting:
			pivot_clip = own.current
			pivot_speed = maxf(pivot_speed, player.velocity.length())
			var foot := skel.find_bone("foot.R" if pivot_clip == &"pivot_r" else "foot.L")
			var free := skel.find_bone("foot.L" if pivot_clip == &"pivot_r" else "foot.R")
			var support := skel.global_transform * skel.get_bone_global_pose(foot).origin
			var raised := skel.global_transform * skel.get_bone_global_pose(free).origin
			var yaw_step := absf(rad_to_deg(angle_difference(previous_yaw, player.facing_yaw)))
			previous_yaw = player.facing_yaw
			largest_step = maxf(largest_step, yaw_step)
			if support.y < player.global_position.y + 0.04 and raised.y > support.y + 0.06:
				if on_one_peg == 0:
					peg_start = support
				foot_drift = maxf(foot_drift, (support - peg_start).slide(Vector3.UP).length())
				on_one_peg += 1
				planted_turn += yaw_step
		elif pivot_clip != &"" and own.current == &"run":
			scrambled = maxf(scrambled, own.animation_player.speed_scale)
	check(pivot_clip in [&"pivot_l", &"pivot_r"], "then pivots round on one peg (%s)" % pivot_clip)
	check(on_one_peg >= 6 and foot_drift < 0.02, "the pivot peg stays planted (drifts %.1f cm over %d frames down)" % [foot_drift * 100, on_one_peg])
	check(on_one_peg >= 14 and planted_turn >= 105.0, "turn visible on one peg for %.2f s through %.1f degrees" % [on_one_peg / 60.0, planted_turn])
	check(largest_step < 12.0, "smooth pivot (largest step %.1f degrees at 60 Hz)" % largest_step)
	check(pivot_speed < 0.7, "he stays on the spot while pivoting (%.2f m/s)" % pivot_speed)
	check(scrambled > 1.3, "then scrambles off with frantic steps (run at %.1fx)" % scrambled)
	for i in 20: await physics_frame
	check(absf(angle_difference(player.facing_yaw, yaw_before)) > 3.0 and own.current == &"run", "and runs the other way")
	Input.action_release("move_right")
	Input.action_release("sprint")
	for i in 60: await physics_frame
	player.teleport(spawn)
	for i in 10: await physics_frame
	# On a keyboard the next key comes a beat after letting go (or both are
	# briefly held, cancelling out); the spin must still happen, both ways.
	print("Keyboard reversals: a late key or an overlap still skids and spins")
	for case in [["gap 5 frames", "move_left", "move_right", 5, false], ["gap 10 frames", "move_right", "move_left", 10, false],
			["both held 4 frames", "move_left", "move_right", 4, true]]:
		player.teleport(spawn)
		for i in 10: await physics_frame
		Input.action_press("sprint")
		Input.action_press(case[1])
		for i in 70: await physics_frame
		if case[4]:
			Input.action_press(case[2])  # both down: no direction for a moment
			for i in case[3]: await physics_frame
			Input.action_release(case[1])
		else:
			Input.action_release(case[1])
			for i in case[3]: await physics_frame
			Input.action_press(case[2])
		var skid := false
		var spun: StringName = &""
		var spin_ticks := 0
		var backtrack := 0.0
		for i in 50:
			await physics_frame
			skid = skid or player.skidding
			if player.pivoting and own.current in [&"pivot_l", &"pivot_r"]:
				spun = own.current
				spin_ticks += 1
				if spin_ticks == 8:
					Input.action_release(case[2])
				elif spin_ticks == 11:
					Input.action_press(case[2])
				elif spin_ticks == 17:
					Input.action_press("move_forward")  # steer diagonally mid-spin
				elif spin_ticks > 17:
					var turned := rad_to_deg(angle_difference(previous_yaw, player.facing_yaw))
					backtrack = maxf(backtrack, turned if spun == &"pivot_r" else -turned)
				previous_yaw = player.facing_yaw
		Input.action_release("move_forward")
		check(backtrack < 0.5, "%s: retarget without unwinding (%.1f degrees back)" % [case[0], backtrack])
		check(spin_ticks >= 25, "%s: brief release mid-turn keeps the pivot clip (%d frames)" % [case[0], spin_ticks])
		check(skid and spun != &"", "%s: skids and pivots (%s)" % [case[0], spun])
		Input.action_release(case[2])
		Input.action_release("sprint")
		for i in 40: await physics_frame
	player.teleport(spawn)
	for i in 10: await physics_frame

	print("Hairpin: too tight to bank, he spins round on one peg with a hop")
	var ctrl: Node = player.get_node("Controller")
	ctrl.process_mode = Node.PROCESS_MODE_DISABLED
	var hp_events: Array[StringName] = []
	var on_hp := func(e: StringName) -> void: hp_events.append(e)
	player.motion.connect(on_hp)
	var hips_bone := skel.find_bone("hips")
	# [label, turn (deg), sprint, expect a hairpin]
	for c in [["130 deg at a sprint", 130.0, true, true], ["70 deg at a sprint (a banked curve)", 70.0, true, false],
			["130 deg at a walk", 130.0, false, false]]:
		player.move_direction = Vector3.ZERO
		player.teleport(spawn)
		for i in 10: await physics_frame
		var d1 := Vector3(-1, 0, 1).normalized()
		player.sprinting = c[2]
		player.move_direction = d1
		for i in 70: await physics_frame
		hp_events.clear()
		var d2 := Basis(Vector3.UP, deg_to_rad(c[1])) * d1
		player.move_direction = d2
		var clip: StringName = &""
		var peg: Array[Vector3] = []
		var lift := 0.0
		var base_y := NAN
		var faced := INF
		var pushed := 0.0
		for i in 45:
			await physics_frame
			if player.hairpinning:
				clip = own.current
				var foot := skel.find_bone("foot.L" if clip == &"hairpin_l" else "foot.R")
				peg.append(skel.global_transform * skel.get_bone_global_pose(foot).origin)
				var hy: float = (skel.global_transform * skel.get_bone_global_pose(hips_bone).origin).y
				if is_nan(base_y): base_y = hy
				lift = maxf(lift, hy - base_y)
			elif clip != &"" and faced == INF:
				faced = rad_to_deg(absf(angle_difference(player.facing_yaw, atan2(-d2.x, -d2.z))))
				for k in 8: await physics_frame
				pushed = Vector2(player.velocity.x, player.velocity.z).length()
		var hairpinned := &"hairpin_left" in hp_events or &"hairpin_right" in hp_events
		if not c[3]:
			check(not hairpinned and not &"skid" in hp_events, "%s: no hairpin (%s)" % [c[0], hp_events])
			continue
		check(hairpinned and not &"skid" in hp_events and clip in [&"hairpin_l", &"hairpin_r"], "%s: a hairpin, not a skid (%s, %s)" % [c[0], hp_events, clip])
		var drift := 0.0
		for q in peg.slice(3, peg.size() - 2):  # once blended in, before he pushes off
			drift = maxf(drift, Vector2(q.x - peg[3].x, q.z - peg[3].z).length())
		check(peg.size() > 8 and drift < 0.08, "  round on his inside peg (it drifts %.1f cm)" % (drift * 100))
		check(lift > 0.02, "  with a little hop (hips up %.1f cm)" % (lift * 100))
		check(faced < 15.0, "  ending up facing the new way (%.0f deg off)" % faced)
		check(pushed > 3.0 and &"scramble" in hp_events, "  and pushes off without losing much speed (%.1f m/s)" % pushed)
	player.motion.disconnect(on_hp)
	player.move_direction = Vector3.ZERO
	player.sprinting = false
	ctrl.process_mode = Node.PROCESS_MODE_INHERIT
	player.teleport(spawn)
	for i in 30: await physics_frame

	print("Follow-through: head and arms lag, overshoot and settle")
	var ft: FollowThrough = own.find_child("FollowThrough", true, false)
	check(ft != null and ft._head >= 0 and ft._arms.size() == 2, "the template gets a follow-through layer on its head and arms")
	Input.action_press("sprint")
	Input.action_press("move_left")
	var trail := 0.0
	for i in 30:
		await physics_frame
		trail = maxf(trail, ft.arm_offsets[0].length())
	check(trail > 0.15, "setting off throws the arms back (%.0f deg)" % rad_to_deg(trail))
	check(ft._soft.size() == 2, "he has a soft belly and bum (jiggle bones)")
	var jiggle := 0.0
	for i in 70:
		await physics_frame
		jiggle = maxf(jiggle, ft.soft_offsets[0].length())
	check(jiggle > 0.004, "his belly jiggles as he runs (%.1f cm)" % (jiggle * 100.0))
	var heading := Vector3(player.velocity.x, 0, player.velocity.z).normalized()
	Input.action_release("move_left")
	var nod := 0.0
	var back := 0.0
	var slosh := 0.0
	for i in 40:
		await physics_frame
		slosh = maxf(slosh, ft.soft_offsets[1].length())
		var tip := ft.head_offset.cross(Vector3.UP).dot(heading)  # + = head thrown forward
		nod = maxf(nod, tip)
		back = minf(back, tip)
	check(nod > 0.1 and back < -0.02, "a hard stop flops the head forward (%.0f deg), then it rocks back (%.0f deg)" % [rad_to_deg(nod), rad_to_deg(back)])
	check(slosh > 0.008, "and his bum sloshes (%.1f cm)" % (slosh * 100.0))
	for i in 40: await physics_frame
	check(ft.head_offset.length() < 0.03 and ft.arm_offsets[0].length() < 0.05, "and settles (%.1f deg)" % rad_to_deg(ft.head_offset.length()))
	check(ft.soft_offsets[0].length() < 0.004 and ft.soft_offsets[1].length() < 0.004, "belly and bum settle too (%.2f cm)" % (ft.soft_offsets[1].length() * 100.0))
	Input.action_release("sprint")
	for i in 20: await physics_frame

	print("Surge: easing off, then driving back up to speed, tucks him forward")
	ctrl.process_mode = Node.PROCESS_MODE_DISABLED
	var surges: Array[float] = []
	var on_motion := func(e: StringName) -> void:
		if e == &"surge": surges.append(player.velocity.length())
	player.motion.connect(on_motion)
	# [label, sprint, stick] phases: cruise, ease off, push again.
	var cases := [
		["sprint let go and pressed again", [[true, 1.0], [false, 1.0], [true, 1.0]], true],
		["stick eased to half and pushed again (sprint held)", [[true, 1.0], [true, 0.45], [true, 1.0]], true],
		["a steady walk, then sprint (not a surge)", [[false, 1.0], [false, 1.0], [true, 1.0]], false],
		["stick jitter near full tilt (not a surge)", [[true, 1.0], [true, 0.88], [true, 1.0]], false],
	]
	for c in cases:
		player.move_direction = Vector3.ZERO
		player.teleport(spawn)
		for i in 10: await physics_frame
		surges.clear()
		# The open diagonals from the spawn (clear for 19 m and 26 m).
		var dir := Vector3(-1, 0, 1).normalized() if cases.find(c) % 2 == 0 else Vector3(1, 0, -1).normalized()
		var head := own.get_attachment(CharacterVisual.ATTACH_HEAD)
		var base_fwd := 0.0
		var base_up := 0.0
		var fwd := -INF
		var up := INF
		var peak := 0.0
		var nodded := 0.0
		for phase in 3:
			player.sprinting = c[1][phase][0]
			player.move_direction = dir * c[1][phase][1]
			for i in [80, 35, 75][phase]:
				await physics_frame
				var rel := head.global_position - player.global_position
				if phase == 0 and i >= 70:  # cruising: where his head normally is
					base_fwd = rel.dot(dir)
					base_up = rel.y
				elif phase == 2 and i < 40:
					fwd = maxf(fwd, rel.dot(dir) - base_fwd)
					up = minf(up, rel.y - base_up)
					peak = maxf(peak, own.tuck)
					nodded = maxf(nodded, rad_to_deg(ft.look_now.x))
		check((surges.size() == 1) == c[2] and surges.size() <= 1,
			"%s: %d surge%s%s" % [c[0], surges.size(), "" if surges.size() == 1 else "s",
				" at %.1f m/s" % surges[0] if surges.size() > 0 else ""])
		if c[2]:
			check(peak > 0.4 and fwd > 0.04 and up < -0.015 and nodded > 12.0,
				"  he tucks forward (%.0f%%), nodding his head %.0f deg: %.0f cm further forward and %.0f cm lower" % [peak * 100, nodded, fwd * 100, -up * 100])
			check(own.tuck < 0.05, "  and unfurls once back up to speed (%.0f%% left, %.1f m/s)" % [own.tuck * 100, player.velocity.length()])
	player.motion.disconnect(on_motion)
	player.move_direction = Vector3.ZERO
	player.sprinting = false
	for i in 40: await physics_frame
	player.teleport(spawn)
	for i in 10: await physics_frame

	print("Head gimbal and spine: he can look about, his back curls")
	var spine_names: Array = []
	for b in ft._spine:
		spine_names.append(String(ft.get_skeleton().get_bone_name(b)))
	check(spine_names.size() == 3, "his back has three parts: %s" % [spine_names])
	var fidgets: Node = player.find_child("IdleFidgets", true, false)
	fidgets.process_mode = Node.PROCESS_MODE_DISABLED
	player.teleport(spawn)
	for i in 30: await physics_frame
	own.set_head_look()
	for i in 60: await physics_frame
	own.set_head_look(0.0, 50.0)
	for i in 5: await physics_frame
	var lead := [rad_to_deg(ft.eyes_now.y), _gaze(ft).y]
	for i in 60: await physics_frame
	var gaze := _gaze(ft)
	check(ft._eyes >= 0 and lead[0] > lead[1], "his eyes dart ahead of his head (eyes %.0f, head %.0f deg after 1/12 s)" % lead)
	check(absf(gaze.y + rad_to_deg(ft.eyes_now.y) - 50.0) < 8.0 and gaze.y > 20.0,
		"then he looks 50 deg to his left: head %.0f, eyes the rest (%.0f)" % [gaze.y, rad_to_deg(ft.eyes_now.y)])
	own.set_head_look(0.0, 120.0)
	for i in 60: await physics_frame
	gaze = _gaze(ft)
	var total := gaze.y + rad_to_deg(ft.eyes_now.y)
	check(gaze.y < 67.0 and total > 85.0 and total < 105.0, "but only so far (asked 120 deg: head %.0f, with eyes %.0f)" % [gaze.y, total])
	own.set_head_look(0.0, 0.0)
	for i in 60: await physics_frame
	var base_at := _head_at(ft)
	own.set_head_look(35.0, 0.0)
	for i in 60: await physics_frame
	gaze = _gaze(ft)
	var slid := _head_at(ft) - base_at
	total = gaze.x + rad_to_deg(ft.eyes_now.x)
	check(absf(total - 35.0) < 8.0 and slid.z < -0.02,
		"he looks down %.0f deg, nodding %.0f about a point inside his head (its base slides back %.1f cm)" % [total, gaze.x, -slid.z * 100])
	own.set_head_look(0.0, 0.0, 20.0)
	for i in 60: await physics_frame
	gaze = _gaze(ft)
	check(gaze.z > 12.0, "and tilts it (%.0f deg)" % gaze.z)
	var facing := -own.global_basis.z
	var left := -own.global_basis.x
	own.look_at_point(own.global_position + facing * 2.0 + left * 2.0 + Vector3.UP * 2.5)
	for i in 60: await physics_frame
	gaze = _gaze(ft) + Vector3(rad_to_deg(ft.eyes_now.x), rad_to_deg(ft.eyes_now.y), 0.0)
	check(gaze.y > 30.0 and gaze.x < -10.0, "and looks at things: up and to his left (yaw %.0f, pitch %.0f)" % [gaze.y, gaze.x])
	check(rad_to_deg(ft.eye_aim_error) < 3.0, "  his eyes right on it (%.1f deg off)" % rad_to_deg(ft.eye_aim_error))
	# Eyes hold a point while he walks (his head bobbing about under them).
	var spot := own.global_position + facing * 3.0 + left * 1.5 + Vector3.UP * 0.6
	own.look_at_point(spot)
	player.move_direction = facing * 0.5
	var worst := 0.0
	for i in 90:
		own.look_at_point(spot)
		await physics_frame
		if i > 30: worst = maxf(worst, rad_to_deg(ft.eye_aim_error))
	player.move_direction = Vector3.ZERO
	check(worst < 6.0, "his eyes stay locked on a point while he walks, head bobbing (at most %.1f deg off)" % worst)
	for i in 60: await physics_frame
	# A target that jumps from one side to the other: the eyes glide over.
	var here := own.global_position
	own.look_at_point(here + facing * 3.0 + left * 2.5 + Vector3.UP * 0.6)
	for i in 60: await physics_frame
	own.look_at_point(here + facing * 3.0 - left * 2.5 + Vector3.UP * 0.6)
	var step := 0.0
	var last := ft.eyes_now
	for i in 40:
		await physics_frame
		step = maxf(step, rad_to_deg((ft.eyes_now - last).length()))
		last = ft.eyes_now
	check(step < 4.0, "and when it jumps across, they glide over rather than snap (at most %.1f deg a frame)" % step)
	own.set_head_look()
	for i in 60: await physics_frame
	check(ft.look_now.length() < 0.02 and ft.eyes_now.length() < 0.02, "then back ahead")
	# The right stick points his gaze while the left one steers.
	ctrl.process_mode = Node.PROCESS_MODE_INHERIT
	Input.action_press("move_right")
	Input.action_press("look_forward")
	var stick_look := 0.0
	for i in 60:
		await physics_frame
		stick_look = maxf(stick_look, absf(own.head_look.y))
	var going := Vector3(player.velocity.x, 0, player.velocity.z).normalized()
	var faces := -own.global_basis.z
	check(stick_look > 45.0 and going.dot(Vector3(faces.x, 0, faces.z).normalized()) > 0.95,
		"the right stick turns his gaze (%.0f deg) while he runs where the left stick says" % stick_look)
	Input.action_release("look_forward")
	Input.action_release("move_right")
	for i in 60: await physics_frame
	ctrl.process_mode = Node.PROCESS_MODE_DISABLED
	fidgets.process_mode = Node.PROCESS_MODE_INHERIT

	print("Spamming left and right: sways, then shakes it off")
	# A couple of relaxed reversals, a second apart, are just turning round.
	for k in 3:
		player.move_direction = Vector3(1 if k % 2 == 0 else -1, 0, 0)
		for i in 60: await physics_frame
	check(not player.shaking, "turning round now and then is fine")
	var void_head: VoidHead = player.get_node("VoidHead")
	var flung_before := void_head.puffs_flung
	var sway := 0.0
	var shook_at := -1
	for i in 240:
		if i % 8 == 0:
			player.move_direction = Vector3(1 if (i / 8) % 2 == 0 else -1, 0, 0)
		await physics_frame
		if not player.shaking:
			sway = maxf(sway, ft.head_offset.length())
		elif shook_at < 0:
			shook_at = i
			break
	check(sway > 0.15, "frantic back-and-forth sways his head (%.0f deg)" % rad_to_deg(sway))
	check(shook_at > 0 and own.current == &"shake_off", "too much and he stops to shake it off (after %.1f s)" % (shook_at / 60.0))
	var head_bone: int = ft._head
	var head_skel: Skeleton3D = ft.get_skeleton()
	var yaws: Array[float] = []
	var top_speed := 0.0
	var squinting := true
	for i in 70:
		await physics_frame
		await process_frame
		if i >= 16 and i <= 36:
			# (a blink already under way may shut them fully for a moment)
			squinting = squinting and own.blinker.amount > 0.75 and (own.blinker.amount < 0.95 or own.blinker._t >= 0.0)
		yaws.append(head_skel.get_bone_pose_rotation(head_bone).get_euler().y)
		if i > 12 and player.shaking: top_speed = maxf(top_speed, Vector2(player.velocity.x, player.velocity.z).length())
	var swings := 0
	for i in range(1, yaws.size()):
		if signf(yaws[i]) != signf(yaws[i - 1]) and absf(yaws[i]) > 0.1: swings += 1
	check(swings >= 4 and top_speed < 0.3, "he stands still shaking his head (%d swings, %.2f m/s)" % [swings, top_speed])
	check(void_head.puffs_flung - flung_before > 40, "and shakes a cloud of smoke off his head (%d puffs)" % (void_head.puffs_flung - flung_before))
	for i in 20: await physics_frame
	check(squinting and own.blinker.squint == 0.0, "eyes stay almost shut through the swings and release on recovery")
	check(not player.shaking, "then he's back in your hands")
	player.move_direction = Vector3.ZERO
	ctrl.process_mode = Node.PROCESS_MODE_INHERIT
	for i in 30: await physics_frame

	print("Void head and collar")
	var body_mesh: MeshInstance3D = player.visual.find_child("Body", true, false)
	var head_mat := body_mesh.get_surface_override_material(void_head.head_surface) as ShaderMaterial
	check(head_mat != null and head_mat.shader == VoidHead.HEAD_SHADER and head_mat.next_pass != null, "his head is the void, outline kept")
	check(void_head.hair != null and void_head.hair.is_visible_in_tree() and void_head.strands.size() > 6, "smoke hair grows from it (%d strands)" % void_head.strands.size())
	check(player.visual.find_child("Collar", true, false) is MeshInstance3D, "he wears his collar")
	var body_mat := body_mesh.get_surface_override_material(void_head.body_surface) as ShaderMaterial
	check(body_mat != null and body_mat.shader == VoidHead.HEAD_SHADER, "his body is the void too")
	var coat: MeshInstance3D = player.visual.find_child("Coat", true, false)
	check(coat != null, "he wears his coat (placeholder)")
	var outline_of := func(mi: MeshInstance3D, i: int):
		var m := mi.get_surface_override_material(i)
		if m == null or not m.next_pass is ShaderMaterial:
			return null
		var c = (m.next_pass as ShaderMaterial).get_shader_parameter("color")
		return c if c != null else &"default"  # the shader's own dark outline
	var is_purple := func(c) -> bool: return typeof(c) == TYPE_COLOR and c == void_head.outline_color
	var void_purple: bool = is_purple.call(outline_of.call(body_mesh, void_head.head_surface)) \
			and is_purple.call(outline_of.call(body_mesh, void_head.body_surface))
	check(void_purple, "the void (head and body) is outlined in purple")
	var clothes_dark := true
	for mi: MeshInstance3D in [coat, player.visual.find_child("Collar", true, false)]:
		for i in mi.mesh.get_surface_count():
			var c = outline_of.call(mi, i)
			clothes_dark = clothes_dark and c != null and (typeof(c) != TYPE_COLOR or c != void_head.outline_color)
	check(clothes_dark, "his clothes (coat, collar) keep the dark outline")
	var coat_skin := coat.get_parent() is Skeleton3D and coat.skin != null if coat else false
	check(coat_skin, "the coat is skinned to his rig, so it moves with every clip")
	var swept := {}
	var lengths := {}
	for gait in [["walk", false], ["sprint", true]]:
		if gait[1]: Input.action_press("sprint")
		Input.action_press("move_left")
		for i in 60: await physics_frame
		await process_frame
		var run_dir := Vector3(player.velocity.x, 0, player.velocity.z).normalized()
		swept[gait[0]] = void_head.sweep_degrees(-run_dir)
		lengths[gait[0]] = void_head._length
		Input.action_release("move_left")
		Input.action_release("sprint")
		for i in 90: await physics_frame
		await process_frame
		swept["rest"] = void_head.sweep_degrees(-run_dir)
		lengths["rest"] = void_head._length
	check(swept["walk"] > swept["rest"] + 10.0 and swept["sprint"] > swept["walk"] + 8.0, "it sweeps back as he moves, more at a sprint (rest %.0f, walk %.0f, sprint %.0f deg)" % [swept["rest"], swept["walk"], swept["sprint"]])
	check(lengths["rest"] < 0.6 and lengths["walk"] > lengths["rest"] + 0.2 and lengths["sprint"] > lengths["walk"], "it's short standing still and streams out with speed (rest %.2f, walk %.2f, sprint %.2f)" % [lengths["rest"], lengths["walk"], lengths["sprint"]])

	print("Idle fidgets")
	var fid: IdleFidgets = player.get_node("IdleFidgets")
	ctrl.process_mode = Node.PROCESS_MODE_DISABLED
	player.move_direction = Vector3.ZERO
	fid.first_wait = 0.5
	fid.gap = 0.5
	fid.fidgets_before_wave = 99
	fid._reset()
	var fidgeted := &""
	for i in 120:
		await physics_frame
		if own.current in IdleFidgets.FIDGETS:
			fidgeted = own.current
			break
	check(fidgeted != &"", "standing still, he fidgets (%s)" % fidgeted)
	player.move_direction = Vector3(1, 0, 0)
	for i in 3: await physics_frame
	check(not own.is_playing_action(), "moving cuts a fidget short")
	for i in 30: await physics_frame
	check(Vector2(player.velocity.x, player.velocity.z).length() > 1.0, "and off he goes")
	player.move_direction = Vector3.ZERO
	for i in 60: await physics_frame
	fid.first_wait = 1000.0
	fid._reset()
	for clip in [&"fidget_sneeze", &"fidget_scratch"]:
		var before := void_head.fidget_puffs
		fid._play(own, clip)
		var tip_local: Array[Vector3] = []
		for i in 150:
			await physics_frame
			var head_inv := void_head._attach.global_transform.affine_inverse()
			tip_local.append(head_inv * void_head.strands[0][VoidHead.POINTS - 1])
		if clip == &"fidget_sneeze":
			var lag := 0.0
			for q in tip_local:
				lag = maxf(lag, q.distance_to(tip_local[0]))
			check(lag > 0.06, "the smoke hair trails his head's moves, not stuck rigid (tip shifts %.2f m)" % lag)
		check(void_head.fidget_puffs - before > 10, "%s lets off void (%d puffs)" % [clip, void_head.fidget_puffs - before])
		for i in 30: await physics_frame
	fid.first_wait = 0.5
	fid.gap = 0.5
	fid.fidgets_before_wave = 2
	own.stop_action()  # the scratch above may still be going
	for i in 30: await physics_frame
	fid._reset()
	var seen: Array[StringName] = []
	var facing_err := 180.0
	var waves := _WaveWatch.new(own)
	for i in 3000:
		await physics_frame
		var c: StringName = own.current if own.is_playing_action() else &""
		waves.look(c, void_head.droop, i)
		if c != &"" and (c in IdleFidgets.FIDGETS or c in IdleFidgets.WAVES) and (seen.is_empty() or seen[-1] != c):
			seen.append(c)
			if c in IdleFidgets.WAVES:
				var cam_back := player.get_viewport().get_camera_3d().global_basis.z
				facing_err = rad_to_deg(absf(angle_difference(player.facing_yaw, atan2(-cam_back.x, -cam_back.z))))
		if seen.size() == 7 and c == &"":
			break
	var fidgets_first := seen.size() == 7 and seen[0] in IdleFidgets.FIDGETS and seen[1] in IdleFidgets.FIDGETS and seen[0] != seen[1]
	check(fidgets_first and seen.slice(2) == IdleFidgets.WAVES and facing_err < 10.0, "fidgets each once, then he faces you: waves, hello?, harder, fed up, both arms (%s, %.0f deg off)" % [seen, facing_err])
	var after_wave := false
	print("Each its own idle, with its own face")
	var beats := waves.beats
	check(beats[&"wave"].cheery == 1.0 and beats[&"wave"].wide == 0.0, "hopeful: smiling eyes")
	check(beats[&"wave_hello"].tilt > 15.0 and beats[&"wave_hello"].wide + beats[&"wave_hello"].cheery + beats[&"wave_hello"].annoyed == 0.0, "hello?: head cocked %.0f deg, plain eyes" % beats[&"wave_hello"].tilt)
	check(beats[&"wave_big"].wide == 1.0 and beats[&"wave_big"].annoyed == 0.0, "insistent: eyes popped wide")
	check(beats[&"wave_fed_up"].annoyed == 1.0 and beats[&"wave_fed_up"].feet < 0.005, "fed up: a flat stare, feet planted")
	check(beats[&"wave_both"].wide == 1.0 and beats[&"wave_both"].shut_up_high == 1.0, "frantic: wide, then screwed shut at the top of the jump")
	check(beats[&"wave_both"].sad == 1.0 and beats[&"wave_both"].droop > 0.9, "then let down: sad lids and limp hair (%.2f)" % beats[&"wave_both"].droop)
	for clip: StringName in [&"wave", &"wave_big", &"wave_both"]:
		check(beats[clip].fist > -0.2, "%s: his fist gets up beside his face (%.0f cm from the middle of his head)" % [clip, beats[clip].fist * 100.0])
		check(beats[clip].longer < 0.001, "%s: his arms keep their length (%.4f m off at most)" % [clip, beats[clip].longer])
	check(beats[&"wave"].feet < beats[&"wave_big"].feet and beats[&"wave_big"].feet < beats[&"wave_both"].feet and beats[&"wave_big"].feet > 0.035,
		"bouncing higher each time (%.1f, %.1f, %.1f cm)" % [beats[&"wave"].feet * 100.0, beats[&"wave_big"].feet * 100.0, beats[&"wave_both"].feet * 100.0])
	check(waves.gaps.size() == 4 and waves.gaps.min() >= fid.gap * 60.0 and waves.gaps.max() < fid.gap * 60.0 + 10.0, "and he just stands for the whole gap between each (%s frames)" % [waves.gaps])
	var off := 0.0
	for clip: StringName in IdleFidgets.WAVES:
		off = maxf(off, _off_standing(own, clip))
	check(off < 2.0, "each starts and ends standing (no joint over %.1f deg off)" % off)
	for i in 420:
		await physics_frame
		if own.is_playing_action() and own.current in IdleFidgets.FIDGETS:
			after_wave = true
	check(not after_wave and own.current == &"flop_lie", "and after the wave he flops down and just lies there (%s)" % fid.describe())
	check(void_head.droop == 0.0 and own.blinker.sad == 0.0, "his hair and his face back to normal")
	player.move_direction = Vector3(1, 0, 0)
	for i in 400:
		await physics_frame
		if not player.frozen:
			break
	player.move_direction = Vector3.ZERO
	fid.first_wait = 20.0
	fid.gap = 20.0
	fid.fidgets_before_wave = 5
	fid._reset()
	ctrl.process_mode = Node.PROCESS_MODE_INHERIT
	for i in 30: await physics_frame

	print("Banking into curves")
	var banks := {}
	for gait in [["walk", false], ["sprint", true]]:
		if gait[1]: Input.action_press("sprint")
		Input.action_press("move_left")
		for i in 60: await physics_frame
		var straight := absf(own.rotation_degrees.z)
		var yaw0 := player.facing_yaw
		Input.action_press("move_forward")  # curve round by 45 degrees
		var peak := 0.0
		for i in 20:
			await physics_frame
			if absf(own.rotation_degrees.z) > absf(peak): peak = own.rotation_degrees.z
		var turned := angle_difference(yaw0, player.facing_yaw)
		banks[gait[0]] = peak
		check(straight < 0.5 and absf(peak) > 2.0 and signf(peak) == signf(turned),
			"%s: banks %.1f deg into a %.0f deg turn (%.1f deg running straight)" % [gait[0], peak, rad_to_deg(turned), straight])
		for i in 40: await physics_frame
		check(absf(own.rotation_degrees.z) < 1.0, "%s: straightens up after the curve (%.1f deg)" % [gait[0], own.rotation_degrees.z])
		Input.action_release("move_forward")
		Input.action_release("move_left")
		Input.action_release("sprint")
		for i in 40: await physics_frame
	check(absf(banks["sprint"]) > absf(banks["walk"]) * 1.4, "banks harder at a sprint (%.1f vs %.1f deg)" % [banks["sprint"], banks["walk"]])
	player.teleport(spawn)
	for i in 10: await physics_frame

	print("Slopes and stairs")
	var grid: WorldGrid = main.find_child("WorldGrid", true, false)
	ctrl.process_mode = Node.PROCESS_MODE_DISABLED
	for course in [["stairs", Vector2i(23, 16)], ["ramp", Vector2i(31, 16)]]:
		var start := grid.cell_to_world(course[1]) + Vector3(0.5, 0.05, 0.0)
		check(grid.get_kind(course[1] + Vector2i(0, -1)) == (WorldGrid.Kind.STAIRS if course[0] == "stairs" else WorldGrid.Kind.RAMP), "%s are painted in the test range map" % course[0])
		player.teleport(start)
		for i in 20: await physics_frame
		for leg in [["up", Vector3(0, 0, -1)], ["down", Vector3(0, 0, 1)]]:
			var lean := 0.0
			var speeds: Array[float] = []
			var cadence := 1.0
			var hops := 0
			var clambered := false
			var clamber_rate := 0.0
			var max_jump := 0.0
			var last_model: float = own._model.position.y
			var last_step: float = own._step_target
			player.move_direction = leg[1]
			for i in 210:
				await physics_frame
				if absf(player.incline) > 0.3:
					lean = own._lean if absf(own._lean) > absf(lean) else lean
					speeds.append(Vector2(player.velocity.x, player.velocity.z).length())
					cadence = maxf(cadence, own._climb_cadence())
				if absf(own._step_target - last_step) > 0.1:
					hops += 1
				last_step = own._step_target
				clambered = clambered or own.current == &"clamber"
				if own.current == &"clamber":
					clamber_rate = maxf(clamber_rate, own.animation_player.speed_scale)
				max_jump = maxf(max_jump, absf(own._model.position.y - last_model))
				last_model = own._model.position.y
			player.move_direction = Vector3.ZERO
			for i in 20: await physics_frame
			var y := player.global_position.y - grid.global_position.y
			speeds.sort()
			var pace: float = speeds[speeds.size() / 2] if not speeds.is_empty() else 0.0
			if leg[0] == "up":
				check(lean > 5.0 and cadence > 1.15 and pace < player.walk_speed * 0.92,
					"%s up: leans in %.1f deg, steps %.2fx quicker, slows to %.2f m/s" % [course[0], lean, cadence, pace])
				check(absf(y - grid.level_height) < 0.1, "%s up: reaches the next level (%.2f m)" % [course[0], y])
			else:
				check(lean < -4.0 and pace > player.walk_speed * 1.08,
					"%s down: leans back %.1f deg, speeds up to %.2f m/s" % [course[0], lean, pace])
				check(absf(y) < 0.1, "%s down: back at the bottom (%.2f m)" % [course[0], y])
			if course[0] == "stairs":
				check(hops >= grid.stair_count() - 1, "stairs %s: climbs onto each step (%d of %d)" % [leg[0], hops, grid.stair_count()])
				check(max_jump < 0.06, "stairs %s: rises onto steps smoothly (at most %.1f cm a frame)" % [leg[0], max_jump * 100])
				if leg[0] == "up":
					check(clambered, "stairs up: clambers on all fours")
					var steps_per_s := 2.0 * clamber_rate / own.animation_player.get_animation(own.clips[&"clamber"]).length
					check(steps_per_s < 3.5, "stairs up: a calm clamber (%.1f steps/s)" % steps_per_s)
			else:
				check(hops == 0 and own._model.position.y == 0.0, "ramp %s: no step hops" % leg[0])
	print("Tripping down a slope too fast")
	player.teleport(grid.cell_to_world(Vector2i(31, 8)) + Vector3(0.5, 0.05, 0.0))
	for i in 20: await physics_frame
	player.sprinting = true
	player.move_direction = Vector3(0, 0, 1)
	var tripped := false
	for i in 200:
		await physics_frame
		if player.sliding and own.current == &"sit_slide":
			tripped = true
			break
	check(tripped, "sprinting down the ramp trips him onto his bottom")
	for i in 12: await physics_frame
	var grade := -rad_to_deg(atan(player.incline))
	check(player.sliding and grade > 8.0 and absf(own._lean - grade) < 5.0,
		"sliding, he's pressed against the slope at its grade (tilted %.0f deg, slope %.0f deg)" % [own._lean, grade])
	var slow := INF
	for i in 150:
		await physics_frame
		slow = minf(slow, Vector2(player.velocity.x, player.velocity.z).length())
		if not player.sliding:
			break
	var ramp_foot: float = grid.cell_to_world(Vector2i(31, 16)).z - 0.5
	var past := player.global_position.z - ramp_foot
	check(not player.sliding and own.current == &"get_up" and past > 0.0 and past < 1.0,
		"slides down and pops back up just past the slope (%.2f m past, %s)" % [past, own.current])
	var previous_offset := ft.head_offset
	var spring_jump := 0.0
	var gather := 0
	while gather < 150 and own.current != &"run":  # the get-up's whip runs on into his stride
		await physics_frame
		gather += 1
		if gather <= 8:
			spring_jump = maxf(spring_jump, ft.head_offset.distance_to(previous_offset))
			previous_offset = ft.head_offset
		slow = minf(slow, Vector2(player.velocity.x, player.velocity.z).length())
	check(spring_jump < deg_to_rad(10.0), "no head spring kick from slide to get-up (peak %.1f deg/frame)" % rad_to_deg(spring_jump))
	check(slow > 3.5, "without losing speed (never below %.1f m/s)" % slow)
	check(own.current == &"run" and gather > 15,
		"gathers his feet, then runs straight on (%s after %.2f s)" % [own.current, gather / 60.0])
	player.sprinting = false
	player.move_direction = Vector3(0, 0, -1)
	for i in 20: await physics_frame
	player.teleport(grid.cell_to_world(Vector2i(31, 8)) + Vector3(0.5, 0.05, 0.0))
	player.move_direction = Vector3(0, 0, 1)
	var walk_tripped := false
	for i in 120:
		await physics_frame
		walk_tripped = walk_tripped or player.sliding
	check(not walk_tripped, "walking down never trips")
	player.move_direction = Vector3.ZERO
	ctrl.process_mode = Node.PROCESS_MODE_INHERIT
	player.teleport(spawn)
	for i in 10: await physics_frame

	print("TECH-01: swapping visuals leaves gameplay unchanged")
	var start := player.global_position
	var paths := {}
	for scene_path in [HOOD, CRITTER, RIG, TEMPLATE]:
		player.teleport(start)
		player.facing_yaw = 0.0
		player.set_visual(load(scene_path))
		for i in 5: await physics_frame
		paths[scene_path] = await _walk(player)
	check(player.visual is GlbCharacterVisual, "a raw .glb is wrapped as a GlbCharacterVisual")
	var same := true
	for scene_path in [CRITTER, RIG, TEMPLATE]:
		for i in paths[HOOD].size():
			same = same and paths[HOOD][i].distance_to(paths[scene_path][i]) < 0.001
	check(same, "identical walk/sprint path with hooded, critter, test rig and template visuals")
	check(paths[HOOD][-1].distance_to(start) > 2.5, "the walk actually moved (%.2f m)" % paths[HOOD][-1].distance_to(start))

	player.teleport(start)
	player.set_visual(load(HOOD))
	Input.action_press("move_right")
	for i in 20: await physics_frame
	var vel := player.velocity
	var pos := player.global_position
	player.set_visual(load(CRITTER))
	check(player.velocity == vel and player.global_position == pos, "swapping mid-walk keeps position and velocity")
	Input.action_release("move_right")

	print("CHAR-02: attachment points")
	for scene_path in [HOOD, CRITTER, RIG, TEMPLATE]:
		player.set_visual(load(scene_path))
		await physics_frame
		var missing := []
		for point in CharacterVisual.ATTACH_POINTS:
			if player.get_attachment(point) == null:
				missing.append(point)
		check(missing.is_empty(), "%s has every attachment point (missing: %s)" % [scene_path.get_file(), missing])
		var v := player.visual
		var hat := v.mount(CharacterVisual.ATTACH_HEAD, load(HAT))
		var neck := v.get_attachment(CharacterVisual.ATTACH_NECK)
		check(hat != null and hat.global_position.y > neck.global_position.y + 0.2, "%s: hat sits above the neck" % scene_path.get_file())
		v.mount(CharacterVisual.ATTACH_HEAD, load(HAT))
		await process_frame
		check(v.get_attachment(CharacterVisual.ATTACH_HEAD).get_child_count() == 1, "%s: remounting replaces the part" % scene_path.get_file())

	print("CHAR-04: GLB import, facing and animation transitions")
	player.teleport(start)
	var glb := player.set_visual(load(RIG)) as GlbCharacterVisual
	await physics_frame
	check(glb.animation_player != null, "AnimationPlayer found")
	check(glb.has_clip(&"idle") and glb.has_clip(&"walk") and glb.has_clip(&"run") and glb.has_clip(&"wave"), "clips mapped: %s" % [glb.clips.keys()])
	check(glb.animation_player.get_animation(glb.clips[&"walk"]).loop_mode == Animation.LOOP_LINEAR, "locomotion clips loop")
	var model_front: Vector3 = (glb.get_child(0) as Node3D).transform.basis * Vector3.BACK
	check(model_front.distance_to(Vector3.FORWARD) < 0.01, "Blender-front (+Z) model faces the motor's forward (-Z)")
	for i in 10: await physics_frame
	check(glb.current == &"idle", "standing still plays idle")
	Input.action_press("move_left")
	for i in 30: await physics_frame
	check(glb.current == &"walk", "walking plays walk (speed scale %.2f)" % glb.animation_player.speed_scale)
	Input.action_press("sprint")
	for i in 30: await physics_frame
	check(glb.current == &"run", "sprinting plays run")
	Input.action_release("sprint")
	Input.action_release("move_left")
	for i in 40: await physics_frame
	check(glb.current == &"idle", "stopping returns to idle")
	var hand := player.get_attachment(CharacterVisual.ATTACH_HAND_R)
	var hand_before := hand.global_position
	check(glb.play_action(&"wave"), "one-off action plays")
	for i in 20: await physics_frame
	check(hand.global_position.distance_to(hand_before) > 0.1, "bone attachment follows the animation")
	for i in 60: await physics_frame
	check(glb.current == &"idle", "returns to locomotion after the action")

	print("Drowning still handled by the controller")
	var deep := _find_deep_water(grid)
	var drowned := [false]
	player.drowned.connect(func(): drowned[0] = true)
	player.teleport(deep + Vector3.UP * 0.5)
	for i in 30: await physics_frame
	check(drowned[0] and player.frozen, "drowns in deep water and freezes")
	for i in 400:
		await physics_frame
		if not player.frozen:
			break
	check(not player.frozen and player.global_position.distance_to(start) < 1.0, "respawns at spawn and regains control")

	print("Blinking (any mesh with a \"blink\" shape)")
	fidgets.process_mode = Node.PROCESS_MODE_DISABLED  # A random sneeze can also shut the eyes.
	own = player.set_visual(load(TEMPLATE)) as GlbCharacterVisual  # earlier checks swapped it out
	for i in 5: await process_frame
	var bl := own.blinker
	check(bl != null and bl.can_blink(), "the template's eyes can blink")
	var eye_mesh: MeshInstance3D = bl._meshes[0][0] if bl.can_blink() else null
	var shut := [false, false]  # fully shut, and the mesh followed
	var blinks0 := bl.count
	# Blinker advances in game seconds. Wall time diverges from those
	# during fixed-rate animation captures and headless regression runs.
	var elapsed := 0.0
	while elapsed < 7.0:
		await process_frame
		elapsed += bl.get_process_delta_time()
		shut[0] = shut[0] or bl.amount > 0.99
		shut[1] = shut[1] or (eye_mesh != null and eye_mesh.get_blend_shape_value(bl._meshes[0][1]) > 0.99)
	check(bl.count > blinks0 and shut[0] and shut[1], "he blinks on his own every few seconds (%d in 7 s, eyes fully shut)" % (bl.count - blinks0))
	bl._wait = 99.0  # no blink of its own during this check
	bl.close_eyes(0.4)
	var held := [0, 0]  # frames shut within the hold, and after it
	elapsed = 0.0
	while elapsed < 0.9:
		await process_frame
		elapsed += bl.get_process_delta_time()
		var at := elapsed * 1000.0
		if at > 100 and at < 400: held[0] += 1 if bl.amount > 0.99 else -1000
		if at > 750: held[1] += 1 if bl.amount < 0.01 else -1000
	check(held[0] > 0 and held[1] > 0, "close_eyes holds them shut (a sneeze), then they open")
	fidgets.process_mode = Node.PROCESS_MODE_INHERIT

	print("Hands and arms stay out of the head (HeadGuard)")
	var guard := own.guard
	check(guard != null and absf(guard.head_ball_radius() - 0.29) < 0.02, "measures the head ball (r %.3f m)" % (guard.head_ball_radius() if guard else 0.0))
	# Waving dives deep; the scratch is posed to rest on his cheek, only just in.
	var dives := {&"wave_both": 0.1, &"fidget_scratch": 0.01}
	for clip: StringName in dives:
		guard.deepest_before = 0.0
		guard.deepest_after = 0.0
		own.play_action(clip, 2.0)
		var t0 := Time.get_ticks_msec()
		while own.is_playing_action() and Time.get_ticks_msec() - t0 < 8000:
			await process_frame
		check(guard.deepest_before > dives[clip] and guard.deepest_after < 0.002,
			"%s: a fist that would sink %.2f m into the head rests on it (%.4f m)" % [clip, guard.deepest_before, guard.deepest_after])

	print("A real shadow: his body casts one")
	check(player.find_children("*", "BlobShadow", true, false).is_empty() and player.get_node_or_null("ContactShadow") == null, "no round contact shadow")
	var casting := own.find_children("*", "MeshInstance3D", true, false).filter(
		func(g): return g.visible and g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	check(not casting.is_empty(), "his body casts the sun's shadow (%s)" % [casting.map(func(g): return g.name)])

	print("Villager template: the same body and clips, a plain orb head")
	var vil := GlbCharacterVisual.wrap(load(VILLAGER).instantiate())
	main.add_child(vil)
	vil.global_position = spawn + Vector3(0, 0, 3)
	for i in 5: await process_frame
	var vclips := vil.clips.keys()
	var pclips := own.clips.keys()
	vclips.sort()
	pclips.sort()
	check(vclips == pclips, "every one of the player's %d clips" % pclips.size())
	var vskel: Skeleton3D = vil.find_children("*", "Skeleton3D", true, false)[0]
	var pskel: Skeleton3D = own.find_children("*", "Skeleton3D", true, false)[0]
	var same_bones := vskel.get_bone_count() == pskel.get_bone_count()
	for b in pskel.get_bone_count():
		same_bones = same_bones and vskel.find_bone(pskel.get_bone_name(b)) == b
	check(same_bones, "the same rig (%d bones, eyes and forearm chain included)" % vskel.get_bone_count())
	var vmeshes := vil.find_children("*", "MeshInstance3D", true, false).map(func(m): return String(m.name))
	check("Head" in vmeshes and "Body" in vmeshes and not "Collar" in vmeshes, "a separate Head (to swap for an animal head) and no collar: %s" % [vmeshes])
	var head_mesh: MeshInstance3D = vil.find_child("Head", true, false)
	check(head_mesh != null and head_mesh.find_blend_shape_by_name(&"blink") >= 0 and vil.blinker.can_blink(), "its eyes blink")
	check(vil.natural_speed.has(&"walk") and absf(vil.natural_speed[&"walk"] - own.natural_speed[&"walk"]) < 0.01, "walks with the same stride (%.2f m/s)" % vil.natural_speed.get(&"walk", 0.0))
	# An animal head with its own "blink" shape blinks once mounted.
	var animal := Node3D.new()
	var animal_eyes := MeshInstance3D.new()
	animal_eyes.mesh = head_mesh.mesh
	animal.add_child(animal_eyes)
	animal_eyes.owner = animal
	var packed := PackedScene.new()
	packed.pack(animal)
	var before := vil.blinker._meshes.size()
	var mounted := vil.mount(CharacterVisual.ATTACH_NECK, packed)
	check(mounted != null and vil.blinker._meshes.size() == before + 1, "a mounted head with a blink shape blinks along")
	var vb0 := vil.blinker.count
	vil.motion_event(&"pivot_left")
	check(vil.blinker.count == vb0 + 1, "blinks as his head whips round (a pivot)")
	vil.play_action(&"wave")
	var grin := 0.0
	for i in 60:
		vil.update_locomotion(0.0, 4.0, 7.0, 1.0 / 60.0)
		await physics_frame
		grin = maxf(grin, vil.blinker.cheery)
	check(grin == 1.0, "a villager waves with the same smile (%.2f)" % grin)
	vil.queue_free()
	animal.free()

	print("FAILED: %d" % failures if failures else "ALL PASSED")
	quit(1 if failures else 0)


## Hold the inputs until speed settles, then track the left foot in the world
## for two seconds, as drawn. While planted (within 1 cm of its lowest point) its
## horizontal position should barely move.
func _foot_slide(player: CharacterMotor, v: GlbCharacterVisual, actions: Array, min_frames: int) -> Dictionary:
	var skeleton: Skeleton3D = v.find_children("*", "Skeleton3D", true, false)[0]
	var foot := skeleton.find_bone("foot.L")
	for a in actions: Input.action_press(a)
	for i in 30: await physics_frame
	var samples := []
	var speed := 0.0
	for i in 120:
		await physics_frame
		await process_frame
		# Where the foot is drawn: the body at its interpolated (drawn) place,
		# posed by the animation as of this frame.
		var drawn := player.get_global_transform_interpolated() * player.global_transform.affine_inverse()
		samples.append(drawn * skeleton.global_transform * skeleton.get_bone_global_pose(foot).origin)
		speed = Vector2(player.velocity.x, player.velocity.z).length()
	var clip := String(v.current)
	for a in actions: Input.action_release(a)
	for i in 30: await physics_frame
	# Planted: low (within 6 mm of ground height, the 20th-percentile foot
	# height, robust to a landing skim) and not swinging (moving under half
	# the body's speed) for at least min_frames frames in a row. Any slide slower than
	# that is measured.
	var heights: Array = samples.map(func(p): return p.y)
	heights.sort()
	var lowest: float = heights[heights.size() / 5] - 0.002
	var swing_speed := speed * 0.5 / Engine.physics_ticks_per_second
	var max_slide := 0.0
	var segments := 0
	var run := []
	samples.append(Vector3(0, INF, 0))
	for i in samples.size():
		var p: Vector3 = samples[i]
		var moved := Vector2(p.x - samples[i - 1].x, p.z - samples[i - 1].z).length() if i > 0 else 0.0
		if p.y < lowest + 0.008 and moved < swing_speed:
			run.append(p)
			continue
		if run.size() >= min_frames:
			segments += 1
			# Slide across the frames actually touching down (the run's lowest
			# 3 mm), not the approach and lift-off around them.
			var floor_y: float = run.map(func(q): return q.y).min()
			var touching := run.filter(func(q): return q.y < floor_y + 0.003)
			for q in touching:
				max_slide = maxf(max_slide, Vector2(q.x - touching[0].x, q.z - touching[0].z).length())
		run = []
	# Each planted left foot is one cycle = two steps, over two seconds.
	return {"clip": clip, "speed": speed, "max_slide": max_slide, "segments": segments, "steps_per_s": segments}


## The neck mount (attach_neck: at the head bone's origin, riding the skull's
## ball joint where the rig has one, which turns with the head).
func _neck_of(ft: FollowThrough) -> Node3D:
	for c in ft.get_skeleton().get_children():
		if c is BoneAttachment3D:
			var point := c.get_node_or_null(NodePath(String(CharacterVisual.ATTACH_NECK)))
			if point:
				return point
	return null


## The head bone's origin as it's drawn this frame, in the skeleton's frame.
func _head_at(ft: FollowThrough) -> Vector3:
	return ft.get_skeleton().global_transform.affine_inverse() * _neck_of(ft).global_position


## Where the head looks, from the skeleton's frame (X his left, Z his front),
## as (pitch + down, yaw + left, roll + left) in degrees, relative to rest.
func _gaze(ft: FollowThrough) -> Vector3:
	var skel := ft.get_skeleton()
	var rest := skel.get_bone_global_rest(ft._head).basis.get_rotation_quaternion()
	# The modifier's pose only lasts the frame: read it off the bone attachment.
	var neck := _neck_of(ft)
	var now := (skel.global_basis.orthonormalized().inverse() * neck.global_basis.orthonormalized()).get_rotation_quaternion()
	var turn := now * rest.inverse()
	var front := turn * Vector3.BACK
	var up := turn * Vector3.UP
	return Vector3(rad_to_deg(asin(-front.y)), rad_to_deg(atan2(front.x, front.z)), rad_to_deg(atan2(up.x, up.y)))


## Walk forward, then sprint right; return sampled positions.
func _walk(player: CharacterMotor) -> Array:
	var samples := []
	Input.action_press("move_forward")
	for i in 40:
		await physics_frame
		if i % 5 == 0: samples.append(player.global_position)
	Input.action_release("move_forward")
	Input.action_press("move_right")
	Input.action_press("sprint")
	for i in 40:
		await physics_frame
		if i % 5 == 0: samples.append(player.global_position)
	Input.action_release("move_right")
	Input.action_release("sprint")
	for i in 20: await physics_frame
	samples.append(player.global_position)
	return samples


func _find_deep_water(grid: WorldGrid) -> Vector3:
	for x in range(0, 80):
		for z in range(0, 80):
			var p := grid.cell_to_world(Vector2i(x, z))
			if grid.get_water_depth_at(p) > grid.deadly_depth + 0.5:
				return p
	return Vector3.ZERO


## The most any joint is turned, in degrees, from how the fidgets start (just
## standing) at a clip's first or last frame.
func _off_standing(own: GlbCharacterVisual, clip: StringName) -> float:
	var anim := own.animation_player.get_animation(own.clips[clip])
	var standing := own.animation_player.get_animation(own.clips[&"fidget_dust"])
	var most := 0.0
	for t in anim.get_track_count():
		var other := standing.find_track(anim.track_get_path(t), Animation.TYPE_ROTATION_3D)
		if anim.track_get_type(t) != Animation.TYPE_ROTATION_3D or other < 0:
			continue
		for at: float in [0.0, anim.length]:
			most = maxf(most, rad_to_deg(anim.rotation_track_interpolate(t, at).angle_to(standing.rotation_track_interpolate(other, 0.0))))
	return most


## What each of his idle waves gets up to, measured from the pose as drawn.
class _WaveWatch:
	var beats := {}
	var gaps: Array[int] = []  # frames standing between one and the next
	var _last := &""
	var _last_at := 0
	var _own: GlbCharacterVisual
	var _fist := Vector3.ZERO  # his higher fist, from the middle of his head
	var _feet := 0.0  # how far off the ground he is: his lower foot
	var _longer := 0.0  # the most any arm joint has slid off its place
	var _tilt := 0.0  # how far his head is cocked to one side, in degrees

	func _init(own: GlbCharacterVisual) -> void:
		_own = own
		var sk := own.get_skeleton()
		var feet := [sk.find_bone("foot.L"), sk.find_bone("foot.R")]
		var skull := sk.find_bone("head")
		sk.skeleton_updated.connect(func() -> void:
			if not sk.is_inside_tree():
				return  # his visual was swapped out
			var head := sk.global_transform * own.guard.head_centre()
			_fist = Vector3.DOWN
			_longer = 0.0
			for side: String in own.guard._arms:
				var arm: Dictionary = own.guard._arms[side]
				var at := sk.global_transform * (sk.get_bone_global_pose(arm.hand) * (arm.fist as Vector3)) - head
				if at.y > _fist.y:
					_fist = at
				for joint: String in ["forearm.", "forearm_mid.", "forearm_end.", "hand."]:
					var bone := sk.find_bone(joint + side)
					_longer = maxf(_longer, sk.get_bone_pose_position(bone).distance_to(sk.get_bone_rest(bone).origin))
			var up := sk.get_bone_global_pose(skull).basis * sk.get_bone_global_rest(skull).basis.inverse() * Vector3.UP
			_tilt = rad_to_deg(absf(atan2(up.x, up.y)))
			_feet = INF
			for foot: int in feet:
				_feet = minf(_feet, sk.get_bone_global_pose(foot).origin.y - sk.get_bone_global_rest(foot).origin.y))

	func look(clip: StringName, droop: float, now: int) -> void:
		if not clip in IdleFidgets.WAVES:
			return
		if clip != _last and _last != &"":
			gaps.append(now - _last_at - 1)
		_last = clip
		_last_at = now
		var b: Dictionary = beats.get_or_add(clip, {"cheery": 0.0, "wide": 0.0, "annoyed": 0.0, "sad": 0.0, "shut_up_high": 0.0, "fist": -INF, "feet": 0.0, "droop": 0.0, "longer": 0.0, "tilt": 0.0})
		for face: String in ["cheery", "wide", "annoyed", "sad"]:
			b[face] = maxf(b[face], _own.blinker.get(face))
		if _feet > 0.1:
			b.shut_up_high = maxf(b.shut_up_high, _own.blinker.amount)
		b.fist = maxf(b.fist, _fist.y)
		b.feet = maxf(b.feet, _feet)
		b.droop = maxf(b.droop, droop)
		b.longer = maxf(b.longer, _longer)
		b.tilt = maxf(b.tilt, _tilt)
