extends SceneTree
## Run with --headless --fixed-fps 60 -s res://tests/test_flop.gd.
## The last idle: the Imp throws himself on his back, lies flat on the ground
## looking up and blinking until he's steered, and gets up as after a tumble;
## kept waiting an hour he glares at the camera first, and takes his time.
## He looks for clear, level ground, and anything that grabs him ends it.

const SkinnedFloor := preload("res://tools/skinned_floor.gd")
## How far off the ground any part of him may lie (metres; a pixel is 0.011).
const FLAT := 0.025
## The most any part may move in one drawn frame as he hands over to the get-up.
const HOP := 0.03

var failures := 0
var player: CharacterMotor
var own: GlbCharacterVisual
var fid: IdleFidgets
var flop: Flop
var posed: Array[Transform3D] = []  # each bone, in the skeleton, after every layer
var drawn := {}  # bone -> where it's drawn this frame (world)
var hop := 0.0  # the furthest any bone moved between two drawn frames
var face := Vector3.ZERO  # which way he looks (world)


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
	own = player.visual
	fid = player.get_node("IdleFidgets")
	flop = fid._flop
	_watch()
	for i in 60: await physics_frame

	print("He throws himself down")
	fid.first_wait = 0.5
	fid._reset()
	fid._fidgets_done = fid.fidgets_before_wave
	fid._waves_done = IdleFidgets.WAVES.size()
	check(fid.describe().begins_with("flop in"), "the flop is up once the waves are done (%s)" % fid.describe())
	await _until(func() -> bool: return flop.phase == Flop.Phase.FALLING, 240)
	var cam_yaw := CharacterVisual.camera_facing_yaw(player.get_viewport().get_camera_3d())
	check(own.current == &"flop" and absf(rad_to_deg(absf(angle_difference(player.facing_yaw, cam_yaw))) - flop.slant) < 8.0, "turned a little off the camera, so he's seen lying at a slant")
	await _until(func() -> bool: return flop.phase == Flop.Phase.LYING, 240)
	for i in 30: await process_frame

	print("and lies there")
	var lows := await _lows()
	for part: String in lows:
		check(absf(lows[part]) < FLAT, "%s on the ground (%.1f cm)" % [part, lows[part] * 100.0])
	check(_out_of_shape() == "", "keeping his shape: elbows straight, nothing stretched or out of place but his head%s" % _out_of_shape())
	var blinks := own.blinker.count
	var at := player.global_position
	for i in 600: await process_frame
	check(flop.phase == Flop.Phase.LYING and player.frozen and player.global_position.distance_to(at) < 0.001, "for as long as he's left")
	check(own.blinker.count > blinks and not own.blinker.emoting(), "blinking as usual (%d in 10 s)" % (own.blinker.count - blinks))
	check(face.y > 0.8, "looking up")

	print("Steered, he gets up as after a tumble")
	var tumbles := player.ragdoll._tumbles.size()
	var head_way := _flat(drawn[own.get_skeleton().find_bone("head")] - drawn[own.get_skeleton().find_bone("hips")])
	var brisk := await _get_up()
	check(brisk.clip, "rolling over with an arm across, up off his hands (get_up_prone)")
	check(brisk.hop < HOP, "straight from how he lay (no part jumps over %.1f cm a frame)" % (brisk.hop * 100.0))
	check((Basis(Vector3.UP, player.facing_yaw) * Vector3.FORWARD).dot(head_way) > 0.98, "facing the way his head lay")
	check(brisk.annoyed == 0.0, "none the worse for it")
	check(player.ragdoll._tumbles.size() == tumbles, "and it's no tumble: it won't bring on a tantrum")
	check(not player.frozen and not player.lying, "free to go")

	print("An hour on, he minds")
	fid.first_wait = 1000.0
	fid._reset()
	fid.play_now(&"flop")
	await _until(func() -> bool: return flop.phase == Flop.Phase.LYING, 240)
	fid.idle_time = fid.long_idle - 1.0
	for i in 90: await process_frame
	player.move_direction = Vector3.RIGHT
	await _until(func() -> bool: return flop.phase == Flop.Phase.GLARING, 10)
	player.move_direction = Vector3.ZERO
	check(flop.phase == Flop.Phase.GLARING, "he doesn't get up right away")
	var before := _off_camera()
	for i in 80: await process_frame
	check(_off_camera() < 25.0 and before > 40.0, "he looks over at the camera (%.0f deg off, from %.0f)" % [_off_camera(), before])
	check(own.blinker.annoyed > 0.95, "annoyed")
	var slow := await _get_up()
	check(slow.clip and slow.annoyed > 0.95, "still annoyed as he gets up")
	check(slow.hop < HOP, "without a jump (%.1f cm)" % (slow.hop * 100.0))
	check(slow.seconds > brisk.seconds * 1.4, "and slower (%.1f s, not %.1f)" % [slow.seconds, brisk.seconds])
	for i in 120: await process_frame
	check(own.blinker.annoyed < 0.05, "then he's over it")

	print("Changing his mind")
	fid.play_now(&"flop")
	for i in 40: await physics_frame
	player.move_direction = Vector3.RIGHT
	for i in 20: await physics_frame
	check(flop.phase == Flop.Phase.NONE and player.velocity.length() > 1.0, "steered before he topples, he just walks off")
	player.move_direction = Vector3.ZERO
	for i in 60: await physics_frame
	fid.play_now(&"flop")
	for i in 95: await physics_frame
	player.move_direction = Vector3.RIGHT
	for i in 2: await physics_frame
	player.move_direction = Vector3.ZERO
	check(flop.phase == Flop.Phase.FALLING, "steered as he falls, he lands first")
	await _until(func() -> bool: return player.ragdoll.rising, 120)
	check(player.ragdoll.rising, "then gets up")
	await _until(func() -> bool: return not player.ragdoll.rising, 400)

	print("Knocked about as he lies")
	fid.play_now(&"flop")
	await _until(func() -> bool: return flop.phase == Flop.Phase.LYING, 240)
	player.ragdoll.go_limp(Vector3(2, 2, 0))
	for i in 5: await physics_frame
	check(player.ragdoll.limp and flop.phase == Flop.Phase.NONE and not player.lying, "the tumble takes over")
	for i in 60: await physics_frame
	player.ragdoll.get_up(false)
	for i in 30: await physics_frame
	check(not player.frozen and not own.is_playing_action(), "and he's himself again after")

	print("Room to lie")
	var spot := player.global_position
	check(is_equal_approx(flop.find_room(cam_yaw), cam_yaw + deg_to_rad(flop.slant)), "in the open he takes his pick")
	var walls: Array[StaticBody3D] = []
	walls.append(_wall(spot + Basis(Vector3.UP, cam_yaw + deg_to_rad(flop.slant)) * Vector3.BACK * 0.8))
	for i in 3: await physics_frame
	var other := flop.find_room(cam_yaw)
	check(not is_nan(other) and not is_equal_approx(other, cam_yaw + deg_to_rad(flop.slant)), "a wall behind him: another way")
	for turn in range(0, 360, 30):
		walls.append(_wall(spot + Basis(Vector3.UP, deg_to_rad(turn)) * Vector3.BACK * 0.8))
	for i in 3: await physics_frame
	check(is_nan(flop.find_room(cam_yaw)), "hemmed in, there's none")
	fid.first_wait = 0.2
	fid._reset()
	fid._fidgets_done = fid.fidgets_before_wave
	fid._waves_done = IdleFidgets.WAVES.size()
	for i in 120: await physics_frame
	check(flop.phase == Flop.Phase.NONE and fid.state == IdleFidgets.State.DONE, "so he stays on his feet (%s)" % fid.describe())

	print("%d failure(s)" % failures)
	quit(1 if failures else 0)


## Follow where every bone ends up each frame. The modifiers' pose can only be
## read as the skeleton updates, but the body may still be moved after that and
## before it's drawn, so where they are is worked out at the end of the frame.
func _watch() -> void:
	var sk := own.get_skeleton()
	var eyes := sk.find_bone("eyes")
	posed.resize(sk.get_bone_count())
	var place := func() -> void:
		hop = 0.0
		for i in posed.size():
			var now := sk.global_transform * posed[i].origin
			hop = maxf(hop, now.distance_to(drawn.get(i, now)))
			drawn[i] = now
		face = sk.global_basis * posed[eyes].basis * sk.get_bone_global_rest(eyes).basis.inverse() * Vector3.BACK
	sk.skeleton_updated.connect(func() -> void:
		for i in posed.size():
			posed[i] = sk.get_bone_global_pose(i)
		(func() -> void: place.call_deferred()).call_deferred())  # after whatever else is put off till then


## How far off the ground the lowest point of each part of him is.
func _lows() -> Dictionary:
	var parts := {"head": ["skull"], "back": ["chest", "midsection"], "seat": ["hips", "bum"], "left fist": ["hand.L"],
		"right fist": ["hand.R"]}
	var sk := own.get_skeleton()
	await sk.skeleton_updated
	var by_bone := SkinnedFloor.lowest_by_bone(sk)
	var lows := {}
	for part: String in parts:
		lows[part] = parts[part].map(func(bone: String) -> float: return by_bone.get(bone, INF) - player.global_position.y).min()
	return lows


## Any part of him that lying down bends, squashes or slides out of place (owner
## request: only his head may give, on his neck).
func _out_of_shape() -> String:
	var sk := own.get_skeleton()
	var anim := own.animation_player.get_animation(own.clips[&"flop_lie"])
	var odd := ""
	for t in anim.get_track_count():
		var bone := String(anim.track_get_path(t).get_concatenated_subnames())
		var rest := sk.get_bone_rest(sk.find_bone(bone))
		match anim.track_get_type(t):
			Animation.TYPE_POSITION_3D:
				if not bone in ["hips", "skull"] and anim.position_track_interpolate(t, 0.0).distance_to(rest.origin) > 0.01:
					odd += ", %s slid" % bone
			Animation.TYPE_SCALE_3D:
				if anim.scale_track_interpolate(t, 0.0).distance_to(Vector3.ONE) > 0.06:
					odd += ", %s squashed" % bone
			Animation.TYPE_ROTATION_3D:
				if bone.begins_with("forearm") and anim.rotation_track_interpolate(t, 0.0).angle_to(rest.basis.get_rotation_quaternion()) > deg_to_rad(8.0):
					odd += ", %s bent" % bone
	return odd


## Steer him till he's on his feet: how long it took, the clip, the furthest
## any bone jumped as it began, and how annoyed he looked.
func _get_up() -> Dictionary:
	var got := {"clip": false, "hop": 0.0, "seconds": 0.0, "annoyed": 0.0}
	player.move_direction = Vector3.RIGHT
	for i in 700:
		await process_frame
		if flop.phase == Flop.Phase.NONE:
			player.move_direction = Vector3.ZERO
		if player.ragdoll.rising:
			got.clip = got.clip or own.current == &"get_up_prone"
			got.seconds += 1.0 / 60.0
			got.annoyed = maxf(got.annoyed, own.blinker.annoyed)
			if got.seconds < 0.2:
				got.hop = maxf(got.hop, hop)
		elif got.clip:
			break
	return got


func _off_camera() -> float:
	return rad_to_deg(face.angle_to(player.get_viewport().get_camera_3d().global_basis.z))


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z).normalized()


func _wall(at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(0.3, 2.0, 0.3)
	body.add_child(shape)
	player.get_parent().add_child(body)
	body.global_position = at
	return body


func _until(done: Callable, frames: int) -> void:
	for i in frames:
		if done.call():
			return
		await physics_frame
