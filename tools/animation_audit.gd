extends SceneTree
## In-place diagnostic. See the animation-audit skill for the live pass.
const FloorProbe := preload("res://tools/skinned_floor.gd")
const RIGS := ["character_template", "villager_template"]
const FPS := 60
## How the game hands from one clip to the next (as glb_character_visual.gd
## plays them): [from, at, to, at, blend seconds]. An "at" is a fraction of
## the clip (1.0 = its last pose), or -1 for any moment of a looping clip
## (the worst is reported). Keep in step with the visual when a handoff changes.
const HANDOFFS := [
	[&"run", -1.0, &"skid", 0.0, 0.08],
	[&"skid", -1.0, &"pivot_l", 0.0, 0.08], [&"skid", -1.0, &"pivot_r", 0.0, 0.08],
	[&"pivot_l", 1.0, &"run", 0.5, 0.08], [&"pivot_r", 1.0, &"run", 0.0, 0.08],
	[&"run", -1.0, &"hairpin_l", 0.0, 0.06], [&"run", -1.0, &"hairpin_r", 0.0, 0.06],
	[&"hairpin_l", 1.0, &"run", 0.0, 0.2], [&"hairpin_r", 1.0, &"run", 0.0, 0.2],
	[&"run", -1.0, &"stop", 0.0, 0.12], [&"stop", 1.0, &"idle", 0.0, 0.2],
	[&"run", -1.0, &"sit_slide", 0.0, 0.12], [&"get_up", 1.0, &"run", 0.0, 0.2],
	[&"subjugated_idle", -1.0, &"subjugated_walk", 0.0, 0.2], [&"subjugated_walk", -1.0, &"subjugated_idle", 0.0, 0.2],
	[&"idle", -1.0, &"be_subjugated", 0.0, 0.04], [&"be_subjugated", 1.0, &"subjugated_idle", 0.0, 0.2],
	[&"wave", 1.0, &"wave_big", 0.0, 0.2], [&"wave_big", 1.0, &"wave_both", 0.0, 0.2], [&"wave_both", 1.0, &"idle", 0.0, 0.2],
]
## A handoff turning a bone faster than this per frame reads as a cut.
const HANDOFF_CUT_DEG := 12.0
var failed := false
var frame := 0
var peaks := {}
var previous: Array[Transform3D] = []
var steps := PackedVector3Array()
var reversals := PackedFloat32Array()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var requested := OS.get_cmdline_user_args()
	for rig in RIGS:
		var scene := load("res://assets/models/%s/%s.glb" % [rig, rig]) as PackedScene
		if not scene:
			quit(1)
			return
		var index := _visual(scene)
		var names := index.clips.keys()
		index.free()
		if not requested.is_empty():
			names = Array(requested)
		if names.is_empty():
			push_error("No animations on " + rig)
			failed = true
		for clip in names:
			if clip == "reset" and requested.is_empty():
				continue
			var visual := _visual(scene)
			if visual.guard == null or not visual.has_clip(clip):
				push_error("%s missing skeleton or clip %s" % [rig, clip])
				failed = true
			else:
				await _scan(visual, clip)
				print("%s/%s frames=%d %s" % [rig, clip, frame, JSON.stringify(peaks)])
			visual.free()
		for h in HANDOFFS:
			if requested.is_empty() or h[0] in requested or h[2] in requested:
				var visual := _visual(scene)
				if visual.has_clip(h[0]) and visual.has_clip(h[2]):
					print("%s/handoff %s->%s %s" % [rig, h[0], h[2], JSON.stringify(handoff(visual, h))])
				visual.free()
	quit(1 if failed else 0)


func _visual(scene: PackedScene) -> GlbCharacterVisual:
	var v := GlbCharacterVisual.new()
	v.add_child(scene.instantiate())
	root.add_child(v)
	return v


func _scan(v: GlbCharacterVisual, clip: StringName) -> void:
	peaks.clear()
	previous.clear()
	frame = 0
	var sk := v.guard.get_skeleton()
	steps.resize(sk.get_bone_count())
	steps.fill(Vector3.ZERO)
	reversals.resize(sk.get_bone_count())
	reversals.fill(0.0)
	var ap := v.animation_player
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var anim := ap.get_animation(v.clips[clip])
	ap.play(v.clips[clip], 0.0)
	var count := ceili(anim.length * FPS)
	# Cross the wrap and include the first two samples of the next cycle.
	if anim.loop_mode != Animation.LOOP_NONE:
		count += 2
	for i in count + 1:
		v.guard.deepest_after = 0.0
		sk.skeleton_updated.connect(_sample.bind(sk, v), CONNECT_ONE_SHOT)
		ap.advance(0.0 if i == 0 else 1.0 / FPS)
		await process_frame
		if frame != i + 1:
			push_error("Missing pose at %s frame %d" % [clip, i])
			failed = true
			return


func _peak(metric: String, value: float, part: StringName, threshold := 0.0) -> void:
	if value > threshold and (not peaks.has(metric) or value > peaks[metric].value):
		peaks[metric] = {"value": snappedf(value, 0.00001), "frame": frame, "part": part}


static func reversal(a: Vector3, b: Vector3) -> float:
	return minf(a.length(), b.length()) if a.dot(b) < -0.8 * a.length() * b.length() else 0.0


static func valid(pose: Transform3D) -> bool:
	return pose.is_finite() and pose.basis.determinant() > 0.000001


func _sample(sk: Skeleton3D, v: GlbCharacterVisual) -> void:
	var poses: Array[Transform3D] = []
	for k in sk.get_bone_count():
		var pose := sk.get_bone_global_pose(k)
		var bone := sk.get_bone_name(k)
		if not valid(pose):
			push_error("Invalid bone %s frame %d" % [bone, frame])
			failed = true
			return
		poses.append(pose)
		if frame > 0:
			var step := sk.global_basis * (pose.origin - previous[k].origin)
			var flip := reversal(steps[k], step)
			_peak("reversal_m", flip, bone, 0.01)
			# A-B-A-B chatter can be much smaller than a single hard turn.
			_peak("jitter_m", minf(flip, reversals[k]), bone, 0.002)
			reversals[k] = flip
			_peak("jump_m", step.length(), bone, 0.10)
			var rotation := pose.basis.get_rotation_quaternion()
			_peak("turn_deg", rad_to_deg(rotation.angle_to(previous[k].basis.get_rotation_quaternion())), bone, 35.0)
			steps[k] = step
	previous = poses
	var low := FloorProbe.lowest(sk)
	if not is_finite(low):
		push_error("Missing or invalid skinned floor sample")
		failed = true
		return
	_peak("below_plane_m", -low, "skin", 0.005)
	_peak("head_overlap_m", v.guard.deepest_after, "arm", 0.001)
	_peak("head_spring_deg", rad_to_deg(v._follow.head_offset.length()), "head")
	frame += 1


## The pose gap where one clip hands to the next: the joint that turns (and
## the bone that moves) furthest between them, and how far per frame the blend
## spreads that over. `cut` marks a gap the blend can't hide.
func handoff(v: GlbCharacterVisual, h: Array) -> Dictionary:
	var to := _pose_at(v, h[2], h[3])
	var to_global: Array = to.global
	var to_local: Array = to.local

	var worst := {}
	var rates: Array[float] = []
	var froms: Array = [h[1]] if h[1] >= 0.0 else range(12).map(func(i: int) -> float: return i / 12.0)
	var sk := v.guard.get_skeleton()
	for at: float in froms:
		var from := _pose_at(v, h[0], at)
		var from_global: Array = from.global
		var from_local: Array = from.local
		var deg := 0.0
		var metres := 0.0
		var turned := ""
		var moved := ""
		for k in from_global.size():
			# Each joint's own turn (what the blend interpolates), not compounded down the arm.
			var d := rad_to_deg((from_local[k] as Basis).get_rotation_quaternion().angle_to((to_local[k] as Basis).get_rotation_quaternion()))
			var m := (sk.global_basis * ((from_global[k] as Transform3D).origin - (to_global[k] as Transform3D).origin)).length()
			if d > deg:
				deg = d
				turned = sk.get_bone_name(k)
			if m > metres:
				metres = m
				moved = sk.get_bone_name(k)
		var frames := maxf(1.0, h[4] * FPS)
		rates.append(deg / frames)
		if worst.is_empty() or deg > worst.gap_deg:
			worst = {"from_at": snappedf(at, 0.01), "gap_deg": snappedf(deg, 0.1), "bone": turned,
				"gap_m": snappedf(metres, 0.001), "moved": moved, "deg_per_frame": snappedf(deg / frames, 0.1),
				"cut": deg / frames > HANDOFF_CUT_DEG}
	if froms.size() > 1:
		# From a loop: the typical moment too, to tell a phase-dependent snap.
		rates.sort()
		worst["median_deg_per_frame"] = snappedf(rates[rates.size() / 2], 0.1)
	return worst


func _pose_at(v: GlbCharacterVisual, clip: StringName, at: float) -> Dictionary:
	var ap := v.animation_player
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	ap.play(v.clips[clip], 0.0)
	ap.seek(at * ap.current_animation_length, true)
	var sk := v.guard.get_skeleton()
	var poses: Array[Transform3D] = []
	var local: Array[Basis] = []
	for k in sk.get_bone_count():
		poses.append(sk.get_bone_global_pose(k))
		local.append(sk.get_bone_pose(k).basis)
	return {"global": poses, "local": local}
