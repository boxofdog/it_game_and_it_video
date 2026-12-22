extends SceneTree
## Run with --headless --fixed-fps 60 -s res://tests/test_void_smoke.gd.
## The Imp's void smoke keeps time with what he's doing: a sneeze and his
## tantrum's plume burst out as he snaps, a shake flings smoke only while his
## head swings and never over his face, scratching off-gasses from under his
## fist (which really touches his cheek), his hair hangs while he slumps, and
## being knocked down ends it all.
## His eyes shine through it, and glow at night only.

## As much of its life as loose smoke takes to burst to full size (size_at in
## void_ink.gdshaderinc).
const BURST := 0.14

var failures := 0
var player: CharacterMotor
var smoke: VoidHead
var fidgets: IdleFidgets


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
	smoke = player.get_node("VoidHead")
	fidgets = player.get_node("IdleFidgets")
	fidgets.first_wait = 1000.0
	fidgets._reset()
	for i in 60: await physics_frame

	print("His eyes")
	var body := player.visual.find_child("Body", true, false) as MeshInstance3D
	var eyes := body.get_surface_override_material(smoke.eye_surface) as ShaderMaterial
	var through := eyes.next_pass as ShaderMaterial
	check(through != null and through.shader == VoidHead.EYES_THROUGH_SHADER, "shine through his own smoke")
	var clock: WorldClock = root.get_node("GameState").clock
	var seen := {}
	for hour: int in [2, 9, 14, 19, 23]:
		clock.set_time(hour, 0)
		for i in 3: await process_frame
		seen[hour] = [eyes.get_shader_parameter("energy"), through.get_shader_parameter("energy")]
	check([2, 23].all(func(h: int) -> bool: return seen[h].min() > 3.0), "glow at night, bright enough to bloom (%s)" % seen)
	check([9, 14, 19].all(func(h: int) -> bool: return seen[h] == [1.0, 1.0]), "and not by day")

	print("No hairline")
	var told: Array = [smoke.hair, smoke._puffs].map(func(m: MultiMeshInstance3D) -> Material: return (m.multimesh.mesh as QuadMesh).material) + [through]
	var lost := 0.0
	for i in 40:
		player.facing_yaw += 0.1  # (the smoke behind his head is drawn on it, so it has to know where that is)
		await process_frame
	await player.visual.get_skeleton().skeleton_updated
	for m: ShaderMaterial in told:
		var head: Vector4 = m.get_shader_parameter("head")
		lost = maxf(lost, Vector3(head.x, head.y, head.z).distance_to(smoke._centre.global_position))
		check(is_equal_approx(head.w, smoke.head_radius), "the smoke knows how big his head is")
	check(lost < 0.03, "and where, to melt into it (%.1f cm off at most)" % (lost * 100.0))

	print("Scratching his face")
	var skin := _FistSkin.new(player.visual)
	var gap := -INF
	var from_fist := 0.0
	var cheek := INF
	fidgets.play_now(&"fidget_scratch")
	var t := 0.0
	var next := smoke._next_puff
	while t < 3.4:
		await process_frame
		t += 1.0 / 60.0
		if t < 0.9:
			next = smoke._next_puff
			continue
		skin.update()
		gap = maxf(gap, skin.gap)
		cheek = minf(cheek, skin.ahead)
		for i in _new_puffs(next, VoidHead.Puff.LOOSE):
			from_fist = maxf(from_fist, smoke._puffs_pos[i].distance_to(skin.middle))
		next = smoke._next_puff
	check(gap < 0.011, "his fist stays on his face all through (at most %.3f m off: a game pixel is 0.011)" % gap)
	check(cheek > 0.03, "on his cheek, where you can see it (%.2f m ahead of his ear or more)" % cheek)
	check(from_fist > 0.0 and from_fist < 0.16, "the smoke comes from under it (within %.2f m)" % from_fist)
	await _calm()

	print("Sneezing")
	fidgets.play_now(&"fidget_sneeze")
	next = smoke._next_puff
	while _new_puffs(next, VoidHead.Puff.LOOSE).is_empty() and player.visual.is_playing_action():
		await process_frame
	var blast := _new_puffs(next, VoidHead.Puff.LOOSE)
	var out_there := 0
	var face := smoke._centre.global_position
	var front := 0.0
	for i in 10: await process_frame
	for i in blast:
		out_there += 1 if smoke._puffs_age[i] > BURST else 0
		front = maxf(front, smoke._puffs_pos[i].distance_to(face))
	check(blast.size() >= 20 and out_there == blast.size(), "all the smoke is out at full size 0.17 s after the choo (%d of %d)" % [out_there, blast.size()])
	check(front > 0.6, "blasted well clear of his face by then (%.2f m)" % front)
	await _calm()

	print("Slumped, nobody waved back")
	var perky := _hair_top()
	fidgets.play_now(&"wave_both")
	for i in 400: await process_frame
	var limp := _hair_top()
	check(limp < 0.75 * perky, "his hair hangs (its tips %.2f m above his head's middle, from %.2f)" % [limp, perky])
	player.visual.stop_action()
	for i in 120: await process_frame
	check(smoke.droop == 0.0 and _hair_top() > 0.9 * perky, "cut short, it lifts again (%.2f m)" % _hair_top())
	await _calm()

	print("Blowing his top")
	player.ragdoll.throw_tantrum()
	while smoke.plume_puffs == 0 and player.ragdoll.rising:
		await process_frame
	var top := 0.0
	for i in 18:
		await process_frame
	for i in VoidHead.SHED_POOL:
		if smoke._puffs_kind[i] == VoidHead.Puff.PLUME and smoke._puffs_age[i] > BURST and smoke._puffs_age[i] < 1.0:
			top = maxf(top, smoke._puffs_pos[i].y - smoke._centre.global_position.y)
	check(top > 0.7, "the plume is up over his head 0.3 s after he blows (%.2f m)" % top)
	while player.ragdoll.rising:
		await process_frame
	player.ragdoll.grumpy_left = 0.0
	await _calm()

	print("Shaking it off")
	await _provoke_shake()
	next = smoke._next_puff
	var on_face := 0
	var last := 0.0
	t = 0.0
	while t < 1.4:
		await process_frame
		t += 1.0 / 60.0
		for i in _new_puffs(next, VoidHead.Puff.LOOSE):
			last = t
			var out := (smoke._puffs_pos[i] - smoke._centre.global_position).normalized()
			on_face += 1 if out.dot(smoke._head_dir(Vector3.FORWARD)) > 0.5 else 0
		next = smoke._next_puff
	check(smoke.puffs_flung > 30 and on_face == 0, "smoke flies off his swinging head, none over his face (%d puffs)" % smoke.puffs_flung)
	check(last < 0.95, "and stops when his head does (last %.2f s in)" % last)
	await _calm()
	await _provoke_shake()
	for i in 18: await process_frame
	player.ragdoll.go_limp(Vector3(1.0, 1.0, 0.0))
	await process_frame
	var flung := smoke.puffs_flung
	for i in 60: await process_frame
	check(player.ragdoll.limp and smoke.puffs_flung == flung, "knocked down mid-shake, no more comes off (%d)" % (smoke.puffs_flung - flung))

	print("FAILED: %d" % failures if failures else "ALL PASSED")
	quit(1 if failures else 0)


func _calm() -> void:
	player.move_direction = Vector3.ZERO
	for i in 100: await process_frame


## Left and right till he's had enough.
func _provoke_shake() -> void:
	for i in 300:
		player.move_direction = Vector3.RIGHT * (1 if (i / 8) % 2 == 0 else -1)
		await process_frame
		if player.shaking:
			break
	player.move_direction = Vector3.ZERO


## The puffs of `kind` let off since `from` was the next to go.
func _new_puffs(from: int, kind: VoidHead.Puff) -> Array[int]:
	var found: Array[int] = []
	var i := from
	while i != smoke._next_puff:
		if smoke._puffs_kind[i] == kind:
			found.append(i)
		i = (i + 1) % VoidHead.SHED_POOL
	return found


## Where the skin of his right fist really is, next to his head ball.
class _FistSkin:
	var gap := 0.0  # nearest skin to the head's (negative: pressed in)
	var ahead := 0.0  # its middle, ahead of the head's
	var middle := Vector3.ZERO
	var _points: PackedVector3Array = []  # in the hand's space
	var _sk: Skeleton3D
	var _hand := -1
	var _guard: HeadGuard
	var _visual: GlbCharacterVisual
	var _pose := Transform3D()
	var _centre := Vector3.ZERO

	func _init(visual: GlbCharacterVisual) -> void:
		_visual = visual
		_sk = visual.guard.get_skeleton()
		_hand = _sk.find_bone("hand.R")
		_guard = visual.guard
		_points = _sk.get_bone_global_rest(_hand).affine_inverse() * (SkinFit.points_by_bone(_sk)[_hand] as PackedVector3Array)
		# The finished pose, before the skeleton puts its own back.
		_sk.skeleton_updated.connect(func() -> void:
			_pose = _sk.global_transform * _sk.get_bone_global_pose(_hand)
			_centre = _sk.global_transform * _guard.head_centre())

	func update() -> void:
		var nearest := INF
		middle = Vector3.ZERO
		for p in _points:
			var at := _pose * p
			nearest = minf(nearest, at.distance_to(_centre))
			middle += at / _points.size()
		gap = nearest - _guard.head_ball_radius()
		ahead = (middle - _centre).dot(-_visual.global_basis.z.normalized())


## How far his hair's tips stand above the middle of his head, on average.
func _hair_top() -> float:
	var sum := 0.0
	for pts in smoke.strands:
		sum += pts[pts.size() - 1].y - smoke._centre.global_position.y
	return sum / smoke.strands.size()
