extends SceneTree
## Run with --headless --fixed-fps 60 -s res://tests/test_villager_states.gd.
## The test villager's three debug modes (Testing, Static, Motionless), the
## Imp shoving it, ragdolls going limp and getting back up, and a
## subjugated villager twitching, and one being subjugated start to finish.

var failures := 0
var player: CharacterMotor
var villager: CharacterMotor
var brain: VillagerBrain


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures += 1


## Degrees between the Imp's `side` arm (shoulder to hand) and the way to
## `at`, along the ground.
func _arm_off(sk: Skeleton3D, side: String, at: Vector3) -> float:
	var shoulder := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("upper_arm." + side)).origin
	var hand := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("hand." + side)).origin
	var arm := (hand - shoulder).slide(Vector3.UP)
	return rad_to_deg(arm.angle_to((at - shoulder).slide(Vector3.UP)))


## How far above level the `side` arm points (degrees).
func _arm_rise(sk: Skeleton3D, side: String) -> float:
	var shoulder := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("upper_arm." + side)).origin
	var hand := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("hand." + side)).origin
	return rad_to_deg(asin((hand - shoulder).normalized().y))


## Degrees the chest is turned from the body (about the vertical).
func _chest_twist(sk: Skeleton3D) -> float:
	var chest := sk.find_bone("chest")
	var turn := sk.get_bone_global_pose(chest).basis.get_rotation_quaternion() * sk.get_bone_global_rest(chest).basis.get_rotation_quaternion().inverse()
	var front := (turn * Vector3.BACK).slide(Vector3.UP)
	return rad_to_deg(front.angle_to(Vector3.BACK))


## How far up the head's front points (the y of its facing, in the skeleton's frame).
func _gaze_up(sk: Skeleton3D) -> float:
	var head := sk.find_bone("head")
	var turn := sk.get_bone_global_pose(head).basis.get_rotation_quaternion() * sk.get_bone_global_rest(head).basis.get_rotation_quaternion().inverse()
	return (turn * Vector3.BACK).y


## How upright the Imp's hair is: the mean of each strand's root-to-tip y share.
func _hair_up(vh: VoidHead) -> float:
	var up := 0.0
	for pts in vh.strands:
		up += (pts[pts.size() - 1] - pts[0]).normalized().y
	return up / maxf(1.0, vh.strands.size())


func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## The lowest point of any of a ragdoll's shapes (world y; the ground here is 0).
func deepest_shape(who: CharacterMotor) -> float:
	var low := INF
	for b in who.ragdoll._bones:
		var shape := (b.get_child(0) as CollisionShape3D).shape
		var xf := b.global_transform
		if shape is SphereShape3D:
			low = minf(low, xf.origin.y - shape.radius)
		elif shape is CapsuleShape3D:
			var half: float = maxf(shape.height * 0.5 - shape.radius, 0.0)
			low = minf(low, xf.origin.y - absf(xf.basis.y.normalized().y) * half - shape.radius)
	return low


## The lowest vertex of a character's meshes as drawn this frame (skinned on
## the CPU from the skeleton's finished pose, physics included). Call it
## from the skeleton's skeleton_updated signal, when that pose is applied.
var mesh_lowest := {}
func _record_mesh_lowest(sk: Skeleton3D, key: String) -> void:
	mesh_lowest[key] = preload("res://tools/skinned_floor.gd").lowest(sk)


func drawn_lowest(who: CharacterMotor) -> float:
	var sk := who.ragdoll._skeleton()
	sk.skeleton_updated.connect(_record_mesh_lowest.bind(sk, who.name), CONNECT_ONE_SHOT)
	for i in 3:
		await process_frame
	return mesh_lowest.get(who.name, -INF)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


## The Imp walks into the villager from 2 m north for `secs`.
func push_villager(secs: float) -> void:
	player.teleport(villager.global_position + Vector3(0, 0.05, -2.0))
	await frames(5)
	player.move_direction = Vector3(0, 0, 1)
	await frames(int(secs * 60))
	player.move_direction = Vector3.ZERO
	player.teleport(brain.home + Vector3(4, 0.05, -4))  # out of the way
	await frames(5)


func _initialize() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await frames(10)
	player = main.find_child("Player", true, false)
	player.get_node("Controller").process_mode = Node.PROCESS_MODE_DISABLED
	player.get_node("IdleFidgets").process_mode = Node.PROCESS_MODE_DISABLED
	villager = main.find_child("TestVillager", true, false)
	brain = villager.get_node("Brain")
	var home := brain.home

	check(brain.mode == VillagerBrain.Mode.TESTING, "the test villager starts out wandering about (Testing)")

	print("Static")
	brain.set_mode(VillagerBrain.Mode.STATIC)
	await frames(2)
	check(brain.mode == VillagerBrain.Mode.STATIC and not villager.pushable, "static: locked to its spot")
	await push_villager(1.5)
	check(flat(villager.global_position, home) < 0.05, "walking into it doesn't move it (%.2f m)" % flat(villager.global_position, home))

	print("Motionless")
	brain.set_mode(VillagerBrain.Mode.MOTIONLESS)
	check(villager.pushable, "it can be shoved")
	await frames(180)
	check(flat(villager.global_position, home) < 0.05, "it doesn't walk off by itself")
	await push_villager(1.5)
	var shoved := flat(villager.global_position, home)
	check(shoved > 0.5, "the Imp shoves it off its spot (%.2f m)" % shoved)
	await frames(60 * 8)
	check(flat(villager.global_position, home) > 0.4, "it stays there for a while (%.1f s to go)" % brain.return_in)
	await frames(60 * 3)
	check(flat(villager.global_position, home) < 0.05, "10 s after the shove it's back on its spot")
	await push_villager(1.0)
	check(flat(villager.global_position, home) > 0.3, "shoved again")
	brain.set_mode(VillagerBrain.Mode.MOTIONLESS)
	await frames(2)
	check(flat(villager.global_position, home) < 0.05, "picking Motionless again sends it straight back")
	player.teleport(home + Vector3(2.0, 0.05, 0.0))  # to its side (it faces +Z)
	await frames(60 * 3)
	var to := player.global_position - villager.global_position
	var err := rad_to_deg(absf(angle_difference(villager.facing_yaw, atan2(-to.x, -to.z))))
	check(err < 12.0, "with the Imp beside it, it turns to face him (%.0f deg off)" % err)
	player.teleport(home + Vector3(6, 0.05, -6))
	await frames(10)

	print("Testing")
	brain.set_mode(VillagerBrain.Mode.TESTING)
	var furthest := 0.0
	var travelled := 0.0
	var last := villager.global_position
	for i in 60 * 25:
		await physics_frame
		furthest = maxf(furthest, flat(villager.global_position, home))
		travelled += flat(villager.global_position, last)
		last = villager.global_position
	check(travelled > 1.0, "it strolls about on its own (%.1f m walked)" % travelled)
	check(furthest < brain.wander_radius + 0.5, "staying near home (at most %.1f m away)" % furthest)
	await push_villager(1.0)
	check(villager.pushable, "and can be shoved")

	print("Static again")
	brain.set_mode(VillagerBrain.Mode.STATIC)
	await frames(2)
	check(flat(villager.global_position, home) < 0.05 and absf(angle_difference(villager.facing_yaw, brain.home_facing)) < 0.01, "switching to static locks it back on its spot, facing as it started")

	print("Ragdoll")
	player.teleport(Vector3(4.5, 0.05, -2.5))
	await frames(10)
	check(player.ragdoll.go_limp(Vector3(1.5, 1.0, 0)), "the Imp goes limp")
	await frames(2)
	var shape := player.get_node("Collision") as CollisionShape3D
	check(shape.disabled and player.frozen, "his capsule is off and he stops steering")
	await frames(120)
	var lowest := INF
	for b in player.ragdoll._bones:
		lowest = minf(lowest, b.global_position.y)
	var hips := player.ragdoll.hips_position()
	check(lowest > -0.05 and hips.y < 0.3, "he flops down onto the ground, not through it (hips %.2f m up, lowest body %.2f)" % [hips.y, lowest])
	check(deepest_shape(player) > -0.03, "his shapes, fitted round his mesh, rest on the ground, not in it (lowest %.3f m)" % deepest_shape(player))
	var drawn: float = await drawn_lowest(player)
	check(drawn > -0.003, "and no part of him as drawn sinks into it: legs, body, arms or head (lowest vertex %.3f m)" % drawn)
	check(flat(hips, Vector3(4.5, 0, -2.5)) > 0.2, "carried along by the shove (%.2f m)" % flat(hips, Vector3(4.5, 0, -2.5)))
	var cam := player.get_viewport().get_camera_3d()
	var on_body: float = flat(cam.get("_focus"), hips)
	check(on_body < 0.2, "the camera follows his body, not the spot he was knocked from (%.2f m off)" % on_body)
	Input.action_press("move_left")
	await frames(3)
	Input.action_release("move_left")
	check(not player.ragdoll.limp and not shape.disabled, "steering gets him back up")
	check(player.ragdoll.rising and player.frozen and player.visual.current == &"get_up_prone",
			"with the prone get-up clip, not steerable meanwhile")
	await frames(2)
	check(not player.find_children("*", "PoseFade", true, false).is_empty(), "blending from the pose he lay in")
	await frames(40)
	var coat := player.find_child("Coat", true, false) as GeometryInstance3D
	var lying_mid: float = coat.get_instance_shader_parameter("lying")
	check(lying_mid > 0.5, "face down in the get-up, his outline keeps clear of the ground as when limp (lying %.2f)" % lying_mid)
	var drawn_up: float = await drawn_lowest(player)
	check(drawn_up > -0.03, "getting up, he doesn't sink into the ground (lowest vertex %.3f m)" % drawn_up)
	var waited := 0
	while player.ragdoll.rising and waited < 60 * 5:
		await physics_frame
		waited += 1
	check(not player.ragdoll.rising and not player.frozen, "up and steerable again after %.1f s" % (waited / 60.0 + 0.7))
	check(player.is_on_floor() and flat(player.global_position, hips) < 0.15, "standing where his hips landed")
	var floors_ok := true
	for g: GeometryInstance3D in player.visual.find_children("*", "GeometryInstance3D", true, false):
		var lying_now = g.get_instance_shader_parameter("lying")
		var feet: float = player.global_position.y - g.global_position.y
		if g.get_instance_shader_parameter("floor_offset") != null:
			floors_ok = floors_ok and absf(float(g.get_instance_shader_parameter("floor_offset")) - feet) < 0.02 \
					and (lying_now == null or float(lying_now) == 0.0)
	check(floors_ok, "standing again, every part's outline (coat and collar too) hugs the floor at his feet, not its own lowest point")

	print("Tantrum")
	var head: VoidHead = player.find_children("*", "VoidHead", false, false)[0]
	var blinker: Blinker = player.visual.blinker
	check(player.ragdoll.tumbles_counted() == 1, "that tumble counts toward a tantrum")
	var scowl := 0.0
	var skel: Skeleton3D = player.visual.find_children("*", "Skeleton3D", true, false)[0]
	var head_bone := skel.find_bone("head")
	var chest_bone := skel.find_bone("chest")
	var head_poses: Array[Quaternion] = []
	var smear := 1.0
	var tilt := 0.0
	var plume_before_bubbles := -1
	for round in 2:
		player.ragdoll.go_limp(Vector3(0, 1.0, 1.0))
		await frames(60)
		player.ragdoll.get_up()
		waited = 0
		while player.ragdoll.rising and waited < 60 * 10:
			await physics_frame
			scowl = maxf(scowl, blinker.scowl)
			if player.ragdoll.tantrums > 0:
				# His head on his chest while he seethes, before he blows.
				if head.bubble_puffs > 0 and head.plume_puffs == 0:
					var rel := skel.get_bone_global_pose(chest_bone).basis.inverse() * skel.get_bone_global_pose(head_bone).basis
					head_poses.append(rel.get_rotation_quaternion())
					smear = maxf(smear, skel.get_bone_pose_scale(head_bone).x)
					# A shake turns round his neck: the head's up axis doesn't roll
					# sideways on the chest (his chin lifting is fine).
					tilt = maxf(tilt, rad_to_deg(asin(absf(rel.y.normalized().x))))
				if plume_before_bubbles < 0 and head.bubble_puffs > 0:
					plume_before_bubbles = head.plume_puffs
			waited += 1
		if round == 0:
			check(player.ragdoll.tantrums == 0 and scowl == 0.0, "the second tumble is just a get-up")
	check(player.ragdoll.tantrums == 1, "the third tumble in a short while ends in a tantrum")
	check(scowl > 0.9, "glaring with angry eyes (scowl %.2f)" % scowl)
	var swing := 0.0
	for a in head_poses:
		for b in head_poses:
			swing = maxf(swing, rad_to_deg(a.angle_to(b)))
	check(swing > 40.0, "shaking his head hard as he seethes (it swings through %.0f degrees)" % swing)
	check(smear > 1.25 and tilt < 10.0, "turning on his neck (rolling at most %.0f degrees sideways) and smearing wide on the fastest swings (%.2fx)" % [tilt, smear])
	check(head.bubble_puffs > 20 and plume_before_bubbles == 0, "smoke bubbling out of his face before he blows (%d puffs)" % head.bubble_puffs)
	check(head.plume_puffs > 40, "and blowing a plume of void smoke out of his head (%d puffs)" % head.plume_puffs)
	check(not player.frozen and player.ragdoll.tumbles_counted() == 0, "then he can go again, the count starting afresh")

	print("Grump")
	check(player.ragdoll.grumpy_left > 8.0, "after the tantrum he's in a grump (%.1f s left)" % player.ragdoll.grumpy_left)
	# Asked to sprint round in a gentle circle (so he meets nothing).
	player.sprinting = true
	var t := 0.0
	var stomp_pace: float = player.visual.natural_speed.get(&"stomp_walk", 0.0)
	var paces: Array[float] = []
	var clips_seen := {}
	var low_scowl := 1.0
	var neck: Node3D = player.visual.get_attachment(CharacterVisual.ATTACH_NECK)
	var neck_ys: Array[float] = []
	var sunk := INF
	while player.ragdoll.grumpy_left > 0.0 and t < 12.0:
		player.move_direction = Vector3(sin(t), 0, cos(t))
		await physics_frame
		t += 1.0 / 60.0
		if t > 1.5 and player.ragdoll.grumpy_left > 1.0:
			paces.append(Vector2(player.velocity.x, player.velocity.z).length())
			clips_seen[player.visual.current] = true
			low_scowl = minf(low_scowl, blinker.scowl)
			neck_ys.append(neck.global_position.y - player.global_position.y)
			if neck_ys.size() % 37 == 0 and neck_ys.size() < 400:
				sunk = minf(sunk, await drawn_lowest(player))
	paces.sort()
	var pace: float = paces[paces.size() / 2] if not paces.is_empty() else 0.0
	check(clips_seen.keys() == [&"stomp_walk"], "he stomps the whole time, whatever he's asked (%s)" % [clips_seen.keys()])
	check(stomp_pace > 0.3 and absf(pace - stomp_pace) < 0.15, "at the stomp's own pace, sprint ignored (%.2f m/s; the clip's feet %.2f)" % [pace, stomp_pace])
	check(low_scowl > 0.9, "scowling all the while (lowest %.2f)" % low_scowl)
	check(head.simmer_puffs > 80, "his head simmering, bubbling smoke as he stomps (%d puffs)" % head.simmer_puffs)
	var bob: float = neck_ys.max() - neck_ys.min()
	check(bob < 0.025, "heavy, not bouncy: his head bobs %.3f m (a walk is about 0.036)" % bob)
	check(sunk > -0.006, "nothing of him dips through the floor as he stomps (lowest vertex %.3f m)" % sunk)
	check(t > 9.0 and t < 11.0, "for about 10 s (%.1f s)" % t)
	for i in 90:
		player.move_direction = Vector3(sin(t), 0, cos(t))
		await physics_frame
		t += 1.0 / 60.0
	check(player.visual.current == &"run" and blinker.scowl == 0.0 and player.pace_override == 0.0, "then he's himself again, sprinting (%s)" % player.visual.current)
	player.sprinting = false
	player.move_direction = Vector3.ZERO
	await frames(60)

	brain.set_mode(VillagerBrain.Mode.MOTIONLESS)
	await frames(2)
	check(villager.ragdoll.go_limp(Vector3(0, 0, 2.0)), "the villager goes limp")
	var up := false
	var lowest_v := INF
	for i in 60 * 10:
		await physics_frame
		if villager.ragdoll.limp and villager.ragdoll.limp_time > 1.5 and lowest_v == INF:
			lowest_v = await drawn_lowest(villager)
		if not villager.ragdoll.limp:
			up = true
			break
	check(up, "and gets back up by itself after lying still (%.1f s limp)" % villager.ragdoll.limp_time)
	check(lowest_v > -0.003, "lying there, nothing of it as drawn sinks into the ground (lowest vertex %.3f m)" % lowest_v)
	await frames(60 * 14)
	check(flat(villager.global_position, home) < 0.05, "motionless, once up it then goes back to its spot")
	brain.set_mode(VillagerBrain.Mode.STATIC)

	print("Subjugated twitching")
	var tw: Twitch = villager.visual.twitch
	tw.rng.seed = 7  # the same twitches every run
	villager.visual.subjugated = true
	var head_peak := 0.0
	var torso_peak := 0.0
	var arm_peak := 0.0
	var t0 := tw.twitches
	var bl: Blinker = villager.visual.blinker
	bl.wince_every = Vector2(1.5, 2.5)  # often enough to see a few in the test
	bl._wince_wait = 1.0
	var winces_from := bl.winces
	var wince_peak := 0.0
	var wince_times := []
	var last_winces := bl.winces
	for i in 60 * 6:
		await physics_frame
		wince_peak = maxf(wince_peak, bl.wince)
		if bl.winces != last_winces:
			wince_times.append(i / 60.0)
			last_winces = bl.winces
		head_peak = maxf(head_peak, rad_to_deg(maxf(absf(tw.head_now.y), absf(tw.head_now.z))))
		torso_peak = maxf(torso_peak, rad_to_deg(tw.torso_now.length()))
		for off: Vector3 in villager.visual._follow.arm_offsets:
			arm_peak = maxf(arm_peak, rad_to_deg(off.length()))
	check(tw.twitches - t0 >= 4, "a subjugated villager twitches every so often (%d in 6 s)" % (tw.twitches - t0))
	var gap := INF
	for k in range(1, wince_times.size()):
		gap = minf(gap, wince_times[k] - wince_times[k - 1])
	check(bl.winces - winces_from >= 2 and wince_peak > 0.99 and gap >= 1.5,
		"one eye twitches half-shut now and then (%d times, gaps of %.1f s or more)" % [bl.winces - winces_from, gap])
	bl.wince_every = Vector2(3.0, 8.0)
	check(head_peak > 20.0 and head_peak < 75.0, "its head snaps round on the ball joint, unnaturally far (up to %.0f deg)" % head_peak)
	check(torso_peak > 2.0, "its torso jerks (up to %.1f deg)" % torso_peak)
	check(arm_peak > 5.0, "and its arms flick and flop (up to %.0f deg)" % arm_peak)
	# A floppy spine, not a bow: the clip barely sags; the goo springs sway it.
	var fsk := villager.visual.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var fchest := fsk.find_bone("chest")
	var sag := rad_to_deg((fsk.get_bone_global_pose(fchest).basis.orthonormalized() * fsk.get_bone_global_rest(fchest).basis.orthonormalized().inverse() * Vector3.UP).angle_to(Vector3.UP))
	check(sag < 25.0, "no longer bowed right over (the chest %.0f deg from upright)" % sag)
	var ft: FollowThrough = villager.visual._follow
	check(is_equal_approx(ft.goo, 1.0), "its spine has gone floppy (goo %.2f)" % ft.goo)
	check(is_equal_approx(ft.arm_hz, villager.visual.subjugated_arm_hz) and is_equal_approx(ft.arm_damping, villager.visual.subjugated_arm_damping),
		"its arm springs have loosened (%.2f Hz, %.2f damping)" % [ft.arm_hz, ft.arm_damping])
	var still_sway := 0.0
	for i in 120:
		await physics_frame
		for off: Vector3 in ft.goo_offsets:
			still_sway = maxf(still_sway, rad_to_deg(off.length()))
	check(still_sway > 8.0, "standing, it sways like goo (up to %.0f deg a joint)" % still_sway)
	brain.process_mode = Node.PROCESS_MODE_DISABLED
	var goo_spot := villager.global_position
	villager.move_direction = Vector3.RIGHT
	await frames(90)
	villager.move_direction = Vector3.ZERO
	var flop := 0.0
	var bent := 0.0
	for i in 90:
		await physics_frame
		var sum := 0.0
		for off: Vector3 in ft.goo_offsets:
			flop = maxf(flop, rad_to_deg(off.length()))
			sum += off.length()
		bent = maxf(bent, rad_to_deg(sum))
	villager.teleport(goo_spot)  # back where it was, for what follows
	await frames(2)
	brain.process_mode = Node.PROCESS_MODE_INHERIT
	check(flop > 12.0, "walking and stopping, its back flops about (up to %.0f deg a joint)" % flop)
	check(flop <= rad_to_deg(ft.goo_max) + 0.1 and bent < 60.0, "bending, never folding (%.0f deg at most a joint, %.0f deg in all)" % [flop, bent])
	villager.visual.subjugated = false
	await frames(120)
	check(tw.amount == 0.0 and rad_to_deg(tw.head_now.length()) < 1.0 and is_equal_approx(ft.arm_hz, villager.visual.arm_hz),
		"freed, it settles (head %.1f deg off, arms %.2f Hz)" % [rad_to_deg(tw.head_now.length()), ft.arm_hz])
	player.visual.subjugated = true
	await frames(120)
	check(player.visual.twitch.amount == 0.0 and player.visual.twitch.twitches == 0, "the Imp never twitches (he can't be subjugated)")
	player.visual.subjugated = false

	print("Being subjugated")
	brain.set_mode(VillagerBrain.Mode.TESTING)
	player.teleport(villager.global_position + Vector3(1.0, 0, 0))
	await frames(2)
	var vsk := villager.visual.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var hips_b := vsk.find_bone("hips")
	var skull_b := vsk.find_bone("skull")
	var rest_hips := vsk.get_bone_global_rest(hips_b).origin.y
	var start_at := villager.global_position
	check(brain.subjugate(player), "the Imp sets about subjugating the villager")
	check(not brain.subjugate(player), "and it can't be started twice")
	var peak := 0.0
	var streak_frames := 0
	var streak_turn := 0.0
	var shove := 0.0
	var jolts := 0
	var last_chest := Quaternion.IDENTITY
	var chest_b := vsk.find_bone("chest")
	var last_yaw := NAN
	var facing_err := 180.0
	var spot_after_push := Vector3.ZERO
	var splayed := true
	var dark_spin := false
	var ring_spin := false
	var rings_held := true
	var imp_spinning := false
	# The Imp's side: one arm shoving, then both rising with it, hair on end,
	# head thrown back when its head snaps back.
	var isk := player.visual.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var void_head: VoidHead = player.get_node("VoidHead")
	var shove_aim := []
	var lunge := 0.0
	var low_rise := 0.0
	var high_rise := 0.0
	var risen_aim := 0.0
	var gaze_before := 0.0
	var gaze_after := -1.0
	var hair_up := 0.0
	var frozen_through := true
	var shook := 0.0
	var last_imp_head := Vector3.ZERO
	var unpinned_tremble := 0.0
	var pinned_tremble := 0.0
	var end_lift := INF
	var end_gaze := 0.0
	var end_tremble := INF
	var end_reach := INF
	var end_throw := INF
	var end_hair := INF
	var rest_gaze := _gaze_up(isk)
	var held_aim := []
	var lead_aim := []
	var mid_gaze := -1.0
	var follow: FollowThrough = player.visual.get(&"_follow")
	var cues: SubjugationChannel = brain._channel
	# His celebration: grinning and clapping as it comes down.
	var clap_lift := -1.0
	var grin := 0.0
	var smacks := 0
	var was_apart := false
	var hand_l := isk.find_bone("hand.L")
	var hand_r := isk.find_bone("hand.R")
	for i in 60 * 12:
		await physics_frame
		var secs := i / 60.0
		var held := brain._channel != null
		if held:
			frozen_through = frozen_through and player.frozen
			await isk.skeleton_updated  # the modifiers' pose (the reach) only holds then
			var chest_at := vsk.global_transform * vsk.get_bone_global_pose(chest_b).origin
			if i == 12:  # mid-shove
				shove_aim = [_arm_off(isk, "R", chest_at), _arm_off(isk, "L", chest_at)]
				lunge = _chest_twist(isk)
			if absf(secs - (cues.rise_at - 0.05)) < 0.5 / 60.0:  # held there, about to rise
				held_aim = [_arm_off(isk, "R", chest_at), _arm_off(isk, "L", chest_at)]
				low_rise = _arm_rise(isk, "R")
			if absf(secs - (cues.rise_at + SubjugationChannel.LEAD * 0.7)) < 0.5 / 60.0:  # lifting, one arm
				lead_aim = [_arm_off(isk, "R", chest_at), _arm_off(isk, "L", chest_at)]
			if absf(secs - (cues.snap_at - 0.2)) < 0.5 / 60.0:
				high_rise = _arm_rise(isk, "R")
				risen_aim = maxf(_arm_off(isk, "R", chest_at), _arm_off(isk, "L", chest_at))
				gaze_before = _gaze_up(isk)
				hair_up = _hair_up(void_head)
			if absf(secs - (cues.snap_at + 0.5)) < 0.5 / 60.0:
				gaze_after = _gaze_up(isk)
			if secs < cues.snap_at - 0.6:  # pushing and lifting
				unpinned_tremble = maxf(unpinned_tremble, follow.tremble)
			elif secs > cues.snap_at:
				pinned_tremble = maxf(pinned_tremble, follow.tremble)
			if player.visual.celebrate > 0.0 and clap_lift < 0.0:
				clap_lift = (vsk.get_bone_global_pose(hips_b).origin.y - rest_hips) / cues.peak
			grin = maxf(grin, player.visual.blinker.cheery)
			if brain._channel != null:  # still held this frame
				end_lift = vsk.get_bone_global_pose(hips_b).origin.y - rest_hips
				end_gaze = _gaze_up(isk)
				end_tremble = follow.tremble
				end_reach = follow.reach
				end_throw = follow.head_throw
				end_hair = void_head.on_end
				if mid_gaze < 0.0 and secs > cues.snap_at + 1.0 and end_lift < cues.peak * 0.55:
					mid_gaze = _gaze_up(isk)  # halfway down
			var head_at := isk.global_transform * isk.get_bone_global_pose(isk.find_bone("head")).origin - player.global_position
			if secs > cues.snap_at + 0.3 and last_imp_head != Vector3.ZERO:
				shook += head_at.distance_to(last_imp_head)
			last_imp_head = head_at
		if i == 6:
			shove = villager.global_position.distance_to(start_at)
		if i == 40:
			spot_after_push = villager.global_position
		var face := villager.visual.blinker
		if i >= 8 and streak_frames == 0:
			splayed = splayed and face.subjugated == 0.0 and face.splay > 0.95
		if face.spin_smear > 0.95:
			dark_spin = dark_spin or (face.splay > 0.95 and not ring_spin)
			ring_spin = ring_spin or (dark_spin and face.subjugated > 0.95)
			imp_spinning = imp_spinning or (held and player.visual.channel_recoil < 0.5)
		if ring_spin:
			rings_held = rings_held and face.subjugated > 0.95
		peak = maxf(peak, vsk.get_bone_global_pose(hips_b).origin.y - rest_hips)
		var f := vsk.get_bone_pose_rotation(skull_b) * Vector3.BACK
		var yaw := atan2(f.x, f.z)
		if not is_nan(last_yaw):
			var turn := rad_to_deg(angle_difference(last_yaw, yaw))
			if villager.visual.blinker.spin_smear > 0.1:
				streak_frames += 1
				streak_turn += turn
		var chest := vsk.get_bone_global_pose(chest_b).basis.get_rotation_quaternion()
		if i > 0 and rad_to_deg(chest.angle_to(last_chest)) > 7.0:
			jolts += 1
		last_chest = chest
		last_yaw = yaw
		if i == 190:  # risen, crucified
			var to_imp := player.global_position - villager.global_position
			facing_err = rad_to_deg(absf(angle_difference(villager.facing_yaw, atan2(-to_imp.x, -to_imp.z))))
		if not brain.is_being_subjugated():
			break
	var pushed := Vector2(spot_after_push.x - player.global_position.x, spot_after_push.z - player.global_position.z).length()
	check(shove > 0.9, "the shove covers %.2f m in the first tenth of a second" % shove)
	check(jolts >= 40, "repeated violent torso jolts (%d frames over 7 deg)" % jolts)
	check(absf(streak_turn) > 8.5 * 360 and streak_frames <= 78,
		"fast one-way spin with eye trails (%.2f turns in %.2f s)" % [absf(streak_turn) / 360.0, streak_frames / 60.0])
	check(villager.visual.blinker.spin_smear == 0.0, "eye trails end with the spin")
	check(pushed > 2.0 and spot_after_push.distance_to(start_at) > 0.8, "locking up, it's shoved back from him (to %.1f m)" % pushed)
	check(peak > 0.6, "it rises into the air (%.2f m)" % peak)
	check(splayed, "the original pills splay at the freeze and stay through the lift and convulsions")
	check(dark_spin and ring_spin and rings_held, "dark trails turn into ringed trails, then stay ringed")
	check(imp_spinning, "the Imp pitches forward during the spin")
	check(facing_err < 15.0, "turning to face him as it rises (%.0f deg off)" % facing_err)
	check(not brain.is_being_subjugated() and villager.visual.subjugated and not villager.frozen, "then it's down, subjugated, and free to go")
	check(absf(vsk.get_bone_global_pose(hips_b).origin.y - rest_hips) < 0.1, "back on the ground")
	check(shove_aim.size() == 2 and shove_aim[0] < 20.0 and shove_aim[1] > 45.0,
		"the Imp shoves with one arm (%.0f deg off it), the other swung clear (%.0f deg)" % (shove_aim if shove_aim.size() == 2 else [0.0, 0.0]))
	check(lunge > 12.0, "twisting his shoulder into the shove (%.0f deg)" % lunge)
	check(cues.rise_at - brain.subjugate_push_time > 0.5, "then holding it there %.2f s before it rises" % (cues.rise_at - brain.subjugate_push_time))
	check(held_aim.size() == 2 and held_aim[0] < 20.0 and held_aim[1] > 45.0,
		"one arm still out at it through the hold (%.0f deg off, other %.0f)" % (held_aim if held_aim.size() == 2 else [0.0, 0.0]))
	check(lead_aim.size() == 2 and lead_aim[0] < 20.0 and lead_aim[1] > 30.0,
		"lifting with that arm alone at first (%.0f deg off, other %.0f)" % (lead_aim if lead_aim.size() == 2 else [0.0, 0.0]))
	check(high_rise - low_rise > 25.0, "his arm rises with it from where it held it (%.0f to %.0f deg)" % [low_rise, high_rise])
	check(risen_aim < 30.0, "both pointed at it once it's up (%.0f deg off at most)" % risen_aim)
	await frames(20)
	check(hair_up > 0.8 and void_head.on_end == 0.0, "his hair stands on end (tips %.2f up), and settles after" % hair_up)
	check(gaze_after - gaze_before > 0.25, "his head's thrown back when its head snaps back (%.2f to %.2f)" % [gaze_before, gaze_after])
	check(unpinned_tremble == 0.0 and pinned_tremble > 0.0,
		"arms steady through the shove and lift, shaking once it's pinned up (%.1f deg)" % rad_to_deg(pinned_tremble))
	check(end_tremble < 0.2 * pinned_tremble, "shaking less and less as it sinks (%.1f deg at the last)" % rad_to_deg(end_tremble))
	check(mid_gaze > rest_gaze + 0.1 and mid_gaze < gaze_after - 0.1,
		"his head comes forward as it sinks (%.2f halfway down, from %.2f)" % [mid_gaze, gaze_after])
	var nod_room := sin(deg_to_rad(player.visual.clap_nod))  # he's clapping by then, nodding along
	check(end_lift < 0.1 and end_reach < 0.02 and end_throw < deg_to_rad(2.0) and end_hair < 0.05 and absf(end_gaze - rest_gaze) < 0.08 + nod_room,
		"conducting it all the way down (%.2f m up at the last), back to neutral by then (reach %.2f, head %.2f vs %.2f, hair %.2f)" % [end_lift, end_reach, end_gaze, rest_gaze, end_hair])
	check(follow.rebound == 0.0, "no letting-go kick at the end")
	check(clap_lift > 0.05 and clap_lift < 0.5, "he starts celebrating as it comes down (%.0f%% of its height up)" % (clap_lift * 100.0))
	var arms := isk.get_bone_global_rest(isk.find_bone("upper_arm.L")).origin.distance_to(isk.get_bone_global_rest(isk.find_bone("upper_arm.R")).origin)
	var clapped := Vector2(INF, 0.0)
	var front := 0.0
	for i in 60:  # it's down: he carries on clapping a moment
		await isk.skeleton_updated
		grin = maxf(grin, player.visual.blinker.cheery)
		var l := isk.global_transform * isk.get_bone_global_pose(hand_l).origin
		var r := isk.global_transform * isk.get_bone_global_pose(hand_r).origin
		clapped = Vector2(minf(clapped.x, l.distance_to(r)), maxf(clapped.y, l.distance_to(r)))
		# A smack: the fists meet (wrists under 0.75) after parting (over 0.95).
		if l.distance_to(r) > arms * 0.95:
			was_apart = true
		elif was_apart and l.distance_to(r) < arms * 0.75:
			smacks += 1
			was_apart = false
		front = maxf(front, ((l + r) * 0.5 - player.global_position).dot(isk.global_basis.z.slide(Vector3.UP).normalized()))
	check(grin > 0.95, "grinning (cheery %.2f)" % grin)
	# Hands measured at the wrists: the fists (balls past them) meet by about 0.75.
	check(clapped.x < arms * 0.75 and smacks >= 5,
		"clapping fast after it lands, bap-bap-bap: wrists %.0f%% to %.0f%% of his shoulder width apart, %d smacks in a second" % [clapped.x / arms * 100.0, clapped.y / arms * 100.0, smacks])
	check(front > arms * 0.6, "out in front of him (wrists %.0f%% of his shoulder width ahead)" % (front / arms * 100.0))
	await frames(ceili((player.visual.clap_after + player.visual.clap_out) * 60) + 10)
	check(follow.clap == 0.0 and player.visual.blinker.cheery < 0.05, "and stops a moment later")
	check(shook > 0.15, "and he shakes (head travels %.2f m)" % shook)
	check(frozen_through and not player.frozen and player.visual.channel_target == null,
		"held still through it and freed once he lets go")
	villager.visual.subjugated = false
	brain.set_mode(VillagerBrain.Mode.STATIC)
	# At half speed wall time passes the snap while the villager is still
	# rising. The Imp must wait for the actual neck key to recoil.
	check(brain.subjugate(player), "a second hold can start after release")
	var ap: AnimationPlayer = villager.visual.animation_player
	ap.speed_scale = 0.5
	await frames(ceili((cues.snap_at + 0.3) * 60))
	check(player.visual.channel_recoil < 0.3 and player.visual.channel_strain == 0.0,
		"slower playback keeps the Imp lifting until the snap")
	await frames(ceili(cues.snap_at * 60))
	check(player.visual.channel_recoil > 0.9 and player.visual.channel_strain > 0.9,
		"the Imp recoils on the delayed snap")

	print("Cleansed")
	ap.speed_scale = 1.0
	for i in 60 * 15:
		if not brain.is_being_subjugated():
			break
		await physics_frame
	brain.set_mode(VillagerBrain.Mode.MOTIONLESS)
	villager.visual.subjugated = false
	await frames(10)
	check(not brain.cleanse(), "a villager that isn't subjugated can't be cleansed")
	villager.visual.subjugated = true
	await frames(40)
	var vf: FollowThrough = villager.visual.get(&"_follow")
	var vbl := villager.visual.blinker
	var rag := villager.ragdoll
	var back := Vector3(sin(villager.facing_yaw), 0.0, cos(villager.facing_yaw))
	var stood_at := villager.global_position
	check(brain.cleanse(), "a subjugated villager can be cleansed")
	var snap := 0.0
	var limp_at := -1.0
	var fell := 0.0
	var on_back_then := false
	var arms_then := Vector2.ZERO
	var face_then := -1.0
	var shut_subjugated := 0  # times the white eyes blink shut
	var was_shut := false
	var swapped_shut := false
	var swapped := false
	var rose_from := -1.0
	var turning := 0
	var braced := 0
	var transferred := false
	var floor_low := INF
	var seq: CleanseSequence = brain._cleanse
	for i in 60 * 15:
		await physics_frame
		var secs := i / 60.0
		if not rag.limp and limp_at < 0.0:
			snap = maxf(snap, vf.head_throw)
		if rag.limp and limp_at < 0.0:
			limp_at = secs
		if limp_at > 0.0 and absf(secs - limp_at - 0.5) < 0.5 / 60.0:
			fell = (rag.hips_position() - stood_at).dot(back)
		if seq.stage == CleanseSequence.Stage.BLINK and seq.blinks == 1 and face_then < 0.0:
			on_back_then = rag.on_back()
			arms_then = rag.arm_spread()
			face_then = rag._face_of(rag._body("head")).y
		var shut := vbl.amount >= 0.99
		if shut and not was_shut and vbl.subjugated > 0.99:
			shut_subjugated += 1
		if not swapped and not villager.visual.subjugated:
			swapped = true
			swapped_shut = vbl.amount >= 0.99 and shut_subjugated == 2
		was_shut = shut
		if rag.rising and rose_from < 0.0:
			rose_from = villager.visual.animation_player.current_animation_position
		if not brain.is_being_cleansed():
			break
		if rag.rising:
			# Sample the final pose, including the ragdoll blend and any spine springs.
			await vsk.skeleton_updated
			floor_low = minf(floor_low, preload("res://tools/skinned_floor.gd").lowest(vsk) - stood_at.y)
			var chest_basis := vsk.get_bone_global_pose(chest_b).basis.orthonormalized()
			var chest_front := chest_basis * vsk.get_bone_global_rest(chest_b).basis.inverse() * Vector3.BACK
			var skull_y := vsk.get_bone_global_pose(skull_b).origin.y
			if absf(chest_front.y) < 0.75 and skull_y < 0.4:
				turning += 1
			var left := vsk.get_bone_global_pose(vsk.find_bone("hand.L")).origin
			var right := vsk.get_bone_global_pose(vsk.find_bone("hand.R")).origin
			if chest_front.y < -0.65 and maxf(left.y, right.y) < 0.15 and left.distance_to(right) > 0.38:
				braced += 1
				var foot_l := vsk.get_bone_global_pose(vsk.find_bone("foot.L")).origin
				var foot_r := vsk.get_bone_global_pose(vsk.find_bone("foot.R")).origin
				if maxf(foot_l.y, foot_r.y) < 0.05 and skull_y > 0.43:
					transferred = true
	check(snap > deg_to_rad(55.0) and limp_at > 0.0 and limp_at < 0.2,
		"its head snaps back (%.0f deg) and it goes down at once (limp after %.2f s)" % [rad_to_deg(snap), limp_at])
	check(fell > 0.12, "knocked over backwards (hips %.2f m back; the head lands much further)" % fell)
	check(on_back_then, "lying on its back for the blinks")
	check(arms_then.x > 45.0 and arms_then.y > 45.0, "arms flopped out from its sides, no nugget (%.0f, %.0f deg)" % [arms_then.x, arms_then.y])
	check(face_then > 0.85, "looking up at the sky as it blinks (face %.2f up)" % face_then)
	check(swapped and swapped_shut, "blinks twice, its own eyes back behind the second blink (%d white blinks)" % shut_subjugated)
	check(rose_from >= 0.0 and rose_from < 0.1, "then rolls onto its belly and gets up (get-up from %.2f s, the roll)" % rose_from)
	check(turning >= 14, "rolls through its side over several poses (%.2f s)" % (turning / 60.0))
	check(braced >= 30 and transferred, "both hands out and low for %.2f s, feet under it before release: %s" % [braced / 60.0, transferred])
	check(floor_low > -0.02 and floor_low < 0.02, "skin stays on the floor through the roll and push (lowest %.3f m)" % floor_low)
	await frames(10)
	check(not rag.limp and not rag.rising and not villager.frozen and not villager.visual.subjugated and vbl.subjugated == 0.0,
		"up again, itself, free to go")
	check(villager.visual.twitch.amount == 0.0, "and done twitching")

	print("ALL PASSED" if failures == 0 else "FAILED: %d" % failures)
	quit(failures)
