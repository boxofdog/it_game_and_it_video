extends SceneTree
## Smooth, seamless movement: noodle arms, gait blending and the creep, soft
## stops, turning on the spot and the head leading turns.
## Run: godot --headless --path . --fixed-fps 60 -s res://tests/test_movement_flow.gd
## Exits non-zero on failure.

var failures := 0
var player: CharacterMotor
var own: GlbCharacterVisual
var ft: FollowThrough


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	player = main.find_child("Player", true, false)
	player.get_node("IdleFidgets").process_mode = Node.PROCESS_MODE_DISABLED
	for i in 30: await physics_frame
	own = player.visual as GlbCharacterVisual
	ft = own._follow
	var spawn := player.global_position
	check(own.has_clip(&"creep") and own.has_clip(&"settle_l") and own.has_clip(&"settle_r") and own.has_clip(&"turn_step"),
		"the template has creep, settle_l/r and turn_step")
	await _noodles()
	player.teleport(spawn)
	await _gaits()
	player.teleport(spawn)
	await _settle()
	player.teleport(spawn)
	await _turn_on_spot()
	player.teleport(spawn)
	await _always_steps(main)
	player.teleport(spawn)
	await _gaze()
	player.teleport(spawn)
	await _spin()
	print("ALL PASSED" if failures == 0 else "FAILED: %d" % failures)
	quit(1 if failures else 0)


func _wait(n: int) -> void:
	for i in n:
		await physics_frame


func _release_all() -> void:
	for a in ["move_left", "move_right", "move_forward", "move_back", "sprint"]:
		Input.action_release(a)


## The hand's bend (degrees), signed about his side axis.
func _hand_bend() -> float:
	var off: Vector3 = ft.noodle_offsets[0][-1]
	return rad_to_deg(off.length()) * signf(off.dot(own.global_basis.x) + 1e-9)


func _noodles() -> void:
	print("Noodle arms: a swing ripples down to the fist, wobbles and settles")
	check(ft.noodle_offsets.size() == 2 and ft.noodle_offsets[0].size() == 4, "four noodle joints down each arm (forearm to hand)")
	var biggest := 0.0
	var capped := true
	Input.action_press("move_left")
	for i in 60:
		await physics_frame
		biggest = maxf(biggest, absf(_hand_bend()))
		for side in 2:
			for j in 4:
				capped = capped and (ft.noodle_offsets[side][j] as Vector3).length() <= ft.noodle_max + 1e-3
	check(biggest > 3.0 and biggest <= rad_to_deg(ft.noodle_max) + 0.1, "walking swings the fist %.1f deg off the arm's line (cap %.0f)" % [biggest, rad_to_deg(ft.noodle_max)])
	check(capped, "every joint stays inside its cap, so the arm can't kink")
	# How often it swings across depends on where in the stride he stops, so
	# stop at a few different moments of it.
	var trace := []
	var flips := 0
	var stops := 5
	for stop in stops:
		if stop > 0:
			Input.action_press("move_left" if stop % 2 == 0 else "move_right")
			await _wait(50 + 3 * stop)
		Input.action_release("move_left")
		Input.action_release("move_right")
		trace.clear()
		for i in 120:
			await physics_frame
			trace.append(_hand_bend())
		for i in range(1, trace.size()):
			if absf(trace[i]) > 1.0 and absf(trace[i - 1]) > 1.0 and signf(trace[i]) != signf(trace[i - 1]):
				flips += 1
	check(flips >= 2 * stops, "stopping, the fist wobbles back and forth (%.1f swings a stop)" % (float(flips) / stops))
	check(absf(trace[-1]) < 2.0, "and settles (%.1f deg after 2 s)" % trace[-1])


func _gaits() -> void:
	print("Gaits: a slow pace creeps; easing through one doesn't; the step rate carries across")
	await _wait(30)
	Input.action_press("move_left", 0.45)
	await _wait(60)
	check(own.current == &"creep", "a gentle tilt creeps (%s at %.2f m/s)" % [own.current, player.velocity.length()])
	check(own.animation_player.speed_scale >= 0.45, "at its own pace, not in slow motion (%.2fx)" % own.animation_player.speed_scale)
	Input.action_press("move_left", 1.0)
	var crept := false
	for i in 40:
		await physics_frame
		crept = crept or (i > 2 and own.current == &"creep")
	check(not crept and own.current == &"walk", "a full push walks, straight out of the creep")
	Input.action_release("move_left")
	await _wait(60)
	Input.action_press("move_right")
	var seen := {}
	for i in 30:
		await physics_frame
		seen[own.current] = true
	check(not seen.has(&"creep"), "setting off at a walk never flashes the creep (%s)" % [seen.keys()])
	_release_all()
	await _wait(60)
	var walk_speed := player.walk_speed
	var sprint_speed := player.sprint_speed
	var creep_at := own._creep_at(walk_speed)
	var jog_at := (walk_speed + sprint_speed) * 0.5
	var worst := 0.0
	for pair in [[&"creep", &"walk", creep_at], [&"walk", &"run", jog_at]]:
		for k in 9:
			var v: float = pair[2] + own.gait_band * (k - 4) / 4.5
			var a: float = own._gait_rate(pair[0], v, creep_at, jog_at) / own.animation_player.get_animation(own.clips[pair[0]]).length
			var b: float = own._gait_rate(pair[1], v, creep_at, jog_at) / own.animation_player.get_animation(own.clips[pair[1]]).length
			worst = maxf(worst, absf(a - b))
	check(worst < 1e-4, "near each switch both gaits step at the same rate, so the cadence never jumps (%.5f)" % worst)


func _settle() -> void:
	print("Soft stops: he steps the back foot up, rocks and settles")
	await _wait(30)
	Input.action_press("move_left")
	await _wait(45)
	Input.action_release("move_left")
	await _wait(2)
	check(own.transition in [&"settle_l", &"settle_r"], "letting go of a walk settles (%s)" % own.transition)
	await _wait(60)
	check(own.transition == &"" and own.current == &"idle", "then idles (%s / %s)" % [own.transition, own.current])
	Input.action_press("move_left")
	await _wait(20)
	Input.action_release("move_left")
	await _wait(3)
	Input.action_press("move_right")
	await _wait(3)
	check(own.transition != &"settle_l" and own.transition != &"settle_r", "steering again cuts the settle short (%s)" % own.transition)
	_release_all()
	await _wait(90)


## Whatever turns a body where it stands, its feet step round with it. The
## facing is set directly here, as villagers, idles and cutscenes do.
func _always_steps(main: Node) -> void:
	print("Any turn where they stand: feet step round")
	var controller := player.get_node("Controller")
	controller.process_mode = Node.PROCESS_MODE_DISABLED
	player.move_direction = Vector3.ZERO
	var villager: CharacterMotor = main.find_child("TestVillager", true, false)
	for child in villager.get_children():
		if child is VillagerBrain:
			child.process_mode = Node.PROCESS_MODE_DISABLED
	villager.move_direction = Vector3.ZERO
	await _wait(60)
	for who: CharacterMotor in [player, villager]:
		var name_ := "the Imp" if who == player else "a villager"
		for turn: Array in [[30.0, 150.0], [90.0, 30.0], [170.0, 150.0], [170.0, 720.0]]:
			await _check_steps(who, turn[0], turn[1], "%s, %.0f° at %.0f°/s" % [name_, turn[0], turn[1]])
		who.visual.play_action(&"wave")
		await _check_steps(who, 170.0, 300.0, name_ + ", in the middle of a clip")
		who.visual.stop_action()
	player.frozen = true
	await _check_steps(player, 170.0, 300.0, "the Imp, frozen")
	player.frozen = false
	player.visual.channel_target = player.global_position + Vector3(2.0, 0.6, 0.0)
	await _check_steps(player, 170.0, 720.0, "the Imp, using his powers")
	player.visual.channel_target = null
	villager.visual.subjugated = true
	await _wait(40)
	await _check_steps(villager, 170.0, 150.0, "a villager, subjugated")
	villager.visual.subjugated = false
	await _wait(40)

	var pairs := own.turn_steps.pairs
	for i in 120:
		player.facing_yaw += deg_to_rad(0.5) * sin(i * 0.9)
		await physics_frame
	check(own.turn_steps.pairs == pairs, "a waver of a degree or so doesn't set him stepping")
	player.facing_yaw += PI
	await _wait(20)
	check(own.turn_steps.pairs == pairs, "nor does being put down facing the other way")
	var hung: Array[float] = []
	for degrees: float in [0.0, 60.0]:  # the same moment of the clip, unturned then turned
		villager.visual.play_action(&"be_subjugated", 1.0, 1.0)
		hung.append((await _turn_feet(villager, degrees, 180.0, 21 if degrees == 0.0 else 1)).moved)
	check(absf(hung[1] - hung[0]) < 0.01, "hanging in the air, a villager's feet just hang as it's turned (%.1f cm of swing, %.1f unturned)" % [hung[1] * 100.0, hung[0] * 100.0])
	villager.visual.stop_action()
	controller.process_mode = Node.PROCESS_MODE_INHERIT
	await _wait(30)


func _check_steps(who: CharacterMotor, degrees: float, rate: float, what: String) -> void:
	var feet := await _turn_feet(who, degrees, rate, 45)
	check(feet.lifts[0] > 0.05 and feet.lifts[1] > 0.05 and feet.slid < maxf(12.0, rate * 0.05) and feet.low > -0.015 and not who.visual.turn_steps.stepping,
		"%s: both feet pick up (%.1f, %.1f cm), sliding no more than %.0f° flat, %.1f cm into the ground, then they stop" % [
			what, feet.lifts[0] * 100.0, feet.lifts[1] * 100.0, feet.slid, maxf(-feet.low, 0.0) * 100.0])


## Turn `who` by `degrees` at `rate` a second and watch the feet as drawn:
## how high each lifts, the lowest either gets (from its rest), how far they
## move about under him, and the most he turns with both of them down.
func _turn_feet(who: CharacterMotor, degrees: float, rate: float, settle: int) -> Dictionary:
	var sk: Skeleton3D = who.visual.get_skeleton()
	var bones := [sk.find_bone("foot.L"), sk.find_bone("foot.R")]
	var at := [Vector3.ZERO, Vector3.ZERO]
	var drawn := func() -> void:
		for k in 2:
			at[k] = sk.get_bone_global_pose(bones[k]).origin - sk.get_bone_global_rest(bones[k]).origin
	sk.skeleton_updated.connect(drawn)
	await _wait(2)
	var from := at.duplicate()
	var out := {"lifts": [0.0, 0.0], "low": INF, "slid": 0.0, "moved": 0.0}
	var flat := 0.0
	var want := who.facing_yaw + deg_to_rad(degrees)
	var left := settle
	while left > 0 or absf(angle_difference(who.facing_yaw, want)) > 0.001:
		var was := who.facing_yaw
		who.facing_yaw = rotate_toward(who.facing_yaw, want, deg_to_rad(rate) / 60.0)
		if is_equal_approx(was, who.facing_yaw):
			left -= 1
		await physics_frame
		for k in 2:
			out.lifts[k] = maxf(out.lifts[k], at[k].y)
			out.low = minf(out.low, at[k].y)
			out.moved = maxf(out.moved, at[k].distance_to(from[k]))
		flat = 0.0 if maxf(at[0].y, at[1].y) > 0.02 else flat + rad_to_deg(absf(angle_difference(was, who.facing_yaw)))
		out.slid = maxf(out.slid, flat)
	sk.skeleton_updated.disconnect(drawn)
	return out


func _turn_on_spot() -> void:
	print("Turning on the spot: feet patter round, head leading; then he walks off")
	await _wait(30)
	var cam := player.get_viewport().get_camera_3d()
	var behind := Basis(Vector3.UP, player.facing_yaw) * Vector3.BACK
	var act := _action_toward(behind, cam)
	var back := _action_dir(act, cam)
	var want := atan2(-back.x, -back.z)
	Input.action_press(act)
	await physics_frame
	await physics_frame
	check(player.turning_on_spot, "a half turn from a standstill turns on the spot")
	var stepped := false
	var max_speed_turning := 0.0
	var led := 0.0
	var frames := 0
	while player.turning_on_spot and frames < 60:
		await physics_frame
		frames += 1
		stepped = stepped or own.turn_steps.stepping
		if absf(angle_difference(player.facing_yaw, want)) > deg_to_rad(45.0):
			max_speed_turning = maxf(max_speed_turning, player.velocity.length())
		if absf(player.heading_lead) > deg_to_rad(60.0):
			led = maxf(led, absf(own.head_look.y) * signf(own.head_look.y * player.heading_lead))
	check(absf(angle_difference(player.facing_yaw, want)) < deg_to_rad(15.0) and frames <= 22,
		"comes round in %.2f s" % (frames / 60.0))
	check(stepped, "his feet stepping round")
	check(max_speed_turning < 0.8, "barely moving until he's most of the way round (%.2f m/s)" % max_speed_turning)
	check(led > 40.0, "his head turns into the turn first (%.0f deg ahead)" % led)
	await _wait(20)
	check(own.transition == &"" and own.current == &"walk", "then walks off (%s)" % own.current)
	check(absf(own.head_look.y) < 5.0, "looking straight ahead again (%.1f deg)" % own.head_look.y)
	Input.action_release(act)
	await _wait(60)
	var ahead := Basis(Vector3.UP, player.facing_yaw) * Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(40.0))
	act = _action_toward(ahead, cam)
	var side := _action_dir(act, cam)
	var small := absf(angle_difference(player.facing_yaw, atan2(-side.x, -side.z)))
	Input.action_press(act)
	await _wait(3)
	if small < deg_to_rad(player.turn_spot_angle):
		check(not player.turning_on_spot, "a small turn just walks off (%.0f deg)" % rad_to_deg(small))
	Input.action_release(act)
	await _wait(30)


func _action_dir(action: String, cam: Camera3D) -> Vector3:
	var dirs := {"move_left": Vector3.LEFT, "move_right": Vector3.RIGHT, "move_forward": Vector3.FORWARD, "move_back": Vector3.BACK}
	return Basis(Vector3.UP, cam.global_rotation.y) * dirs[action]


func _gaze() -> void:
	print("Looking up and down goes by the screen: cursor or stick above his head looks up, below looks down")
	_release_all()
	var ctrl = player.get_node("Controller")
	var cam := player.get_viewport().get_camera_3d()
	var cam_fwd := -cam.global_basis.z
	var toward_cam := -Vector3(cam_fwd.x, 0, cam_fwd.z).normalized()
	for facing in [["facing the camera", toward_cam], ["facing away", -toward_cam]]:
		player.move_direction = facing[1]
		await _wait(12)
		player.move_direction = Vector3.ZERO
		await _wait(40)
		ctrl.process_mode = Node.PROCESS_MODE_DISABLED
		var head := cam.unproject_position(ctrl._eyes())
		var half := player.get_viewport().get_visible_rect().size.y * 0.5
		var looks := []
		var rect := player.get_viewport().get_visible_rect().grow(-2.0)
		for dy in [-0.8, 0.8]:
			var at := (head + Vector2(0, dy * half)).clamp(rect.position, rect.end)
			for i in 50:
				ctrl._track_cursor(cam, at)
				await physics_frame
			looks.append(own.head_look.x)
		check(looks[0] < -10.0 and looks[1] > 15.0, "%s: cursor above his head looks up %.0f deg, below looks down %.0f deg" % [facing[0], -looks[0], looks[1]])
		ctrl.process_mode = Node.PROCESS_MODE_INHERIT
		looks = []
		for act in ["look_forward", "look_back"]:
			Input.action_press(act, 1.0)
			await _wait(50)
			looks.append(own.head_look.x)
			Input.action_release(act)
		check(looks[0] < -15.0 and looks[1] > 15.0, "%s: stick up looks up %.0f deg, stick down looks down %.0f deg" % [facing[0], -looks[0], looks[1]])
		check(absf(own.head_look.y) <= 100.0, "and never cranks his head round past its limit (%.0f deg)" % own.head_look.y)
	var eyes: Vector3 = ctrl._eyes()
	var aim := eyes + Vector3(0, 0, -3)
	var prev: float = ctrl._tilt(eyes, aim, -1.0).y
	var steady := true
	for k in range(1, 41):
		var y: float = ctrl._tilt(eyes, aim, -1.0 + k / 20.0).y
		steady = steady and y < prev + 1e-4 and absf(y - prev) < 0.12
		prev = y
	check(steady, "the tilt changes steadily from full up to full down, never jumping")
	await _wait(30)


func _spin() -> void:
	print("Spinning round and round: arms out like a little kid")
	_release_all()
	await _wait(40)
	var start_yaw := player.facing_yaw
	var t := 0.0
	var spun := 0.0
	var highest := 0.0
	var once := 0.0
	var early := -1.0
	var droop_lo := INF
	var droop_hi := 0.0
	# Both hands' height over the chest, as drawn (after every modifier).
	var sk: Skeleton3D = ft.get_skeleton()
	var hand_ids := [sk.find_bone("hand.L"), sk.find_bone("hand.R"), sk.find_bone("chest")]
	var hand_sum := [0.0, 0.0, 0]
	var sample := func() -> void:
		if player.spin > 0.99:
			var c := sk.get_bone_global_pose(hand_ids[2]).origin.y
			hand_sum[0] += sk.get_bone_global_pose(hand_ids[0]).origin.y - c
			hand_sum[1] += sk.get_bone_global_pose(hand_ids[1]).origin.y - c
			hand_sum[2] += 1
	sk.skeleton_updated.connect(sample)
	for i in 330:  # the stick circled once a second, for five and a half seconds
		t += 1.0 / 60.0
		player.move_direction = Vector3(sin(TAU * t + start_yaw), 0, cos(TAU * t + start_yaw))
		await physics_frame
		spun = maxf(spun, player.spin)
		highest = maxf(highest, ft.arms_out)
		if i == 60:
			once = spun
		if early < 0.0 and player.spin > 0.5:
			early = ft.arms_out
		if i > 270 and ft.arm_droop.size() > 0:
			droop_lo = minf(droop_lo, ft.arm_droop[0])
			droop_hi = maxf(droop_hi, ft.arm_droop[0])
	sk.skeleton_updated.disconnect(sample)
	check(once < 0.05, "one circle of the stick isn't enough (%.2f)" % once)
	var n: int = maxi(hand_sum[2], 1)
	check(hand_sum[2] > 30 and absf(hand_sum[0] - hand_sum[1]) / n < 0.03, "both arms out, not just one: hands %.2f and %.2f m over his chest" % [hand_sum[0] / n, hand_sum[1] / n])
	check(spun > 0.9 and not player.shaking, "circling the stick winds him up into a spin (%.2f), no shake-off" % spun)
	check(rad_to_deg(highest) > 70.0, "his arms fling out to the sides (%.0f deg)" % rad_to_deg(highest))
	check(early >= 0.0 and rad_to_deg(early) < 40.0, "they start low as he gets going (%.0f deg half way into the spin)" % rad_to_deg(early))
	check(rad_to_deg(droop_hi - droop_lo) > 8.0, "and drift down and back up as he spins (%.0f deg)" % rad_to_deg(droop_hi - droop_lo))
	player.move_direction = Vector3.ZERO
	await _wait(150)
	check(player.spin < 0.05 and ft.arms_out < 0.02, "let go, the arms drop back down (spin %.2f)" % player.spin)
	var order := ["move_forward", "move_left", "move_back", "move_right"]
	spun = 0.0
	for i in 16:  # W, A, S, D in turn, four keys a second (real input)
		Input.action_press(order[i % 4])
		for f in 15:
			await physics_frame
			spun = maxf(spun, player.spin)
		Input.action_release(order[i % 4])
	check(spun > 0.5 and not player.shaking, "WASD in turn, briskly, spins him too (%.2f), no shake-off" % spun)
	player.move_direction = Vector3.ZERO
	await _wait(150)
	spun = 0.0
	for i in 16:  # the same, but lazily: two keys a second
		Input.action_press(order[i % 4])
		for f in 30:
			await physics_frame
			spun = maxf(spun, player.spin)
		Input.action_release(order[i % 4])
	check(spun < 0.05, "WASD in turn, lazily, doesn't (%.2f)" % spun)
	player.move_direction = Vector3.ZERO
	await _wait(150)
	spun = 0.0
	for i in 8:  # frantic left-right: the shake-off's, never a spin
		var act := "move_left" if i % 2 == 0 else "move_right"
		Input.action_press(act)
		for f in 10:
			await physics_frame
			spun = maxf(spun, player.spin)
		Input.action_release(act)
	check(spun < 0.05, "left-right spam is not a spin (%.2f)" % spun)
	player.move_direction = Vector3.ZERO
	await _wait(200)
	spun = 0.0
	t = 0.0
	for i in 240:  # a lazy curve: a quarter turn a second
		t += 1.0 / 60.0
		player.move_direction = Vector3(sin(TAU * 0.25 * t), 0, cos(TAU * 0.25 * t))
		await physics_frame
		spun = maxf(spun, player.spin)
	check(spun < 0.05, "walking a curve never counts (%.2f)" % spun)
	player.move_direction = Vector3.ZERO
	await _wait(60)


## The move action whose screen direction is closest to a world direction.
func _action_toward(dir: Vector3, cam: Camera3D) -> String:
	var best := ""
	var best_dot := -INF
	var yaw := cam.global_rotation.y
	var dirs := {"move_left": Vector3.LEFT, "move_right": Vector3.RIGHT, "move_forward": Vector3.FORWARD, "move_back": Vector3.BACK}
	for a in dirs:
		var d: Vector3 = Basis(Vector3.UP, yaw) * dirs[a]
		if d.dot(dir) > best_dot:
			best_dot = d.dot(dir)
			best = a
	return best
