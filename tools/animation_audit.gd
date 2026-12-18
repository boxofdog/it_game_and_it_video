extends SceneTree
## In-place diagnostic. See the animation-audit skill for the live pass.
const FloorProbe := preload("res://tools/skinned_floor.gd")
const RIGS := ["character_template", "villager_template"]
const FPS := 60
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
