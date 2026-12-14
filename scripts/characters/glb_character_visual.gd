class_name GlbCharacterVisual
extends CharacterVisual
## Wraps a character exported from Blender as .glb so the motor can drive it.
## Assign the .glb straight to a CharacterMotor's `visual_scene` (it is wrapped
## automatically) or make a scene with this script and the .glb as a child.
##
## What it expects (see assets/models/README.md):
## - Model facing you in Blender's Front view; that arrives facing +Z, so it is
##   turned around to face the motor's -Z.
## - Animations named idle / walk / run (any prefix like "Armature|" is fine).
##   They are looped and cross-faded at matching phase. If the rig has foot
##   bones (foot.L), each cycle's planted stride is measured on load and the
##   playback rate set so a planted foot moves exactly with the ground: cadence
##   follows speed and feet don't slide. Without feet, walk/run_anim_speed apply.
## - Attachment points: empties named attach_head etc. parented to bones, or
##   else they are made from bones named head (neck end) / hand.L / hand.R /
##   chest. Without an attach_head empty, hats go on top of the mesh.
## - Optional transition clips: `stop` (a hard stop from a run, ending at rest)
##   and `skid` (looped while braking into a turnaround).
## The whole body also leans and squashes/stretches on springs: a dip before
## setting off, stretching as it speeds up, squashing as it brakes, with a slow
## wobble back to rest.

const BONE_ATTACHMENTS := {
	"head": ATTACH_NECK,
	"handl": ATTACH_HAND_L,
	"handr": ATTACH_HAND_R,
	"chest": ATTACH_BODY,
}
const LOCOMOTION := [&"idle", &"walk", &"run"]
const LOOPED := [&"idle", &"walk", &"run", &"skid"]

## Yaw added so Blender's Front view becomes the character's front.
@export var facing_offset_degrees: float = 180.0
@export var blend_time: float = 0.2
## Fallback ground speed (m/s) at which walk/run look right at 1x, used only
## when the rig has no foot bones to measure.
@export var walk_anim_speed: float = 4.0
@export var run_anim_speed: float = 7.0
## Lean forward when speeding up and back when stopping (degrees at most).
@export var max_accel_lean: float = 7.0
@export var accel_lean_per_ms2: float = 0.35
@export_group("Squash and stretch")
## Height change per m/s² of acceleration (+ stretches, braking squashes).
@export var stretch_per_ms2: float = 0.0012
@export var max_stretch: float = 0.06
## Spring for lean and squash: wobble frequency (Hz) and damping (1 = none).
@export var spring_hz: float = 2.5
@export_range(0.1, 1.0) var spring_damping: float = 0.45
## Dip before setting off (squash speed, per second), bigger into a sprint.
@export var start_dip: float = 0.5
@export var sprint_start_dip: float = 0.8
## Stretch when pushing off out of a turnaround (per second).
@export var pivot_push: float = 0.7
@export_group("")
## Letting go above this speed (m/s) is a hard stop: plays `stop`.
@export var hard_stop_speed: float = 2.5
## Draw the model on the low-res pixel grid (orthographic cameras), so it
## moves in whole pixels like the camera does instead of shimmering.
@export var pixel_snap: bool = true

var animation_player: AnimationPlayer
## Maps our names (idle, walk, run, or any action) to the clip's real name.
var clips: Dictionary = {}
var current: StringName = &""
## Measured ground speed (m/s) of each locomotion clip at 1x playback.
var natural_speed: Dictionary = {}
var _action_playing := false
var _last_speed := 0.0
var _accel := 0.0
## A transition clip in control of the body (&"stop", &"skid") or &"".
var transition: StringName = &""
var _stretch := 0.0
var _stretch_vel := 0.0
var _lean := 0.0
var _lean_vel := 0.0
var _model: Node3D
var _model_local: Transform3D


## Wrap an instantiated .glb scene.
static func wrap(model: Node) -> GlbCharacterVisual:
	var v := GlbCharacterVisual.new()
	v.name = "GlbVisual"
	v.add_child(model)
	return v


func _ready() -> void:
	for child in get_children():
		if child is Node3D:
			child.rotation.y += deg_to_rad(facing_offset_degrees)
			if _model == null:
				_model = child
				_model_local = child.transform
				# Placed by _process every frame (see pixel_snap).
				child.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var players := find_children("*", "AnimationPlayer", true, false)
	rotation_order = EULER_ORDER_YXZ  # lean is applied after facing
	animation_player = players.front() if not players.is_empty() else null
	if animation_player:
		# Animate every rendered frame: with physics interpolation the body is
		# also drawn moving every frame, so planted feet stay planted.
		animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
		_index_clips()
		animation_player.animation_finished.connect(_on_animation_finished)
	_add_bone_attachments()
	if animation_player:
		_measure_strides()


func _process(_delta: float) -> void:
	if _model == null:
		return
	var drawn := get_global_transform_interpolated() * _model_local
	var cam := get_viewport().get_camera_3d()
	var view_height := get_viewport().get_visible_rect().size.y
	if pixel_snap and cam and cam.projection == Camera3D.PROJECTION_ORTHOGONAL and view_height > 0.0:
		var texel := cam.size / view_height
		var b := cam.global_basis
		var local := b.inverse() * drawn.origin
		drawn.origin = b * Vector3(snappedf(local.x, texel), snappedf(local.y, texel), local.z)
	_model.global_transform = drawn


func _index_clips() -> void:
	for full in animation_player.get_animation_list():
		var key := StringName(String(full).get_slice("|", String(full).get_slice_count("|") - 1).to_lower())
		clips[key] = full
		if key in LOOPED:
			animation_player.get_animation(full).loop_mode = Animation.LOOP_LINEAR


func _add_bone_attachments() -> void:
	for skeleton: Skeleton3D in find_children("*", "Skeleton3D", true, false):
		for i in skeleton.get_bone_count():
			var key := _normalize(skeleton.get_bone_name(i))
			if not BONE_ATTACHMENTS.has(key) or get_attachment(BONE_ATTACHMENTS[key]):
				continue
			var bone_attach := BoneAttachment3D.new()
			bone_attach.bone_name = skeleton.get_bone_name(i)
			skeleton.add_child(bone_attach)
			var point := Marker3D.new()
			point.name = String(BONE_ATTACHMENTS[key])
			bone_attach.add_child(point)
			_attachments[BONE_ATTACHMENTS[key]] = point
		# No hat empty: sit hats on the top of the head mesh, above the head bone.
		var head := skeleton.find_bone("head")
		if head >= 0 and get_attachment(ATTACH_HEAD) == null:
			var top := -INF
			for mesh: MeshInstance3D in skeleton.find_children("*", "MeshInstance3D", true, false):
				top = maxf(top, (mesh.transform * mesh.get_aabb()).end.y)
			var bone_attach := BoneAttachment3D.new()
			bone_attach.bone_name = skeleton.get_bone_name(head)
			skeleton.add_child(bone_attach)
			var point := Marker3D.new()
			point.name = String(ATTACH_HEAD)
			point.position.y = top - skeleton.get_bone_global_rest(head).origin.y
			bone_attach.add_child(point)
			_attachments[ATTACH_HEAD] = point


static func _normalize(bone: String) -> String:
	var out := ""
	for c in bone.to_lower():
		if c >= "a" and c <= "z":
			out += c
	return out


## For each walk/run clip, sample the left foot through one cycle. The foot is
## planted while it is at its lowest; the distance it travels then, over the
## time it stays planted, is the ground speed that clip matches at 1x.
func _measure_strides() -> void:
	var skeleton: Skeleton3D = find_children("*", "Skeleton3D", true, false).front() if not find_children("*", "Skeleton3D", true, false).is_empty() else null
	var foot := -1
	if skeleton:
		for i in skeleton.get_bone_count():
			if _normalize(skeleton.get_bone_name(i)) in ["footl", "leftfoot"]:
				foot = i
	if foot < 0:
		return
	var to_world := skeleton.global_transform.basis
	for clip in [&"walk", &"run"]:
		if not has_clip(clip):
			continue
		var length := animation_player.get_animation(clips[clip]).length
		animation_player.play(clips[clip])
		var samples := []
		for i in 64:
			animation_player.seek(length * i / 64.0, true)
			var pos := to_world * skeleton.get_bone_global_pose(foot).origin
			samples.append(pos)
		# Planted = near the lowest point; take the median foot speed there so a
		# few landing/lift-off samples (or import jitter) don't skew it.
		var lowest: float = samples.map(func(v): return v.y).min()
		var highest: float = samples.map(func(v): return v.y).max()
		var limit := lowest + maxf(0.01, (highest - lowest) * 0.15)
		var speeds := []
		for i in 64:
			var a: Vector3 = samples[i]
			var b: Vector3 = samples[(i + 1) % 64]
			if a.y < limit and b.y < limit:
				speeds.append(absf(b.z - a.z) / (length / 64.0))
		if speeds.size() >= 4:
			speeds.sort()
			natural_speed[clip] = speeds[speeds.size() / 2]
	animation_player.stop()
	animation_player.seek(0.0, true)


func has_clip(clip: StringName) -> bool:
	return clips.has(clip)


func update_locomotion(speed: float, walk_speed: float, sprint_speed: float, delta: float) -> void:
	_accel = lerpf(_accel, (speed - _last_speed) / maxf(delta, 0.001), clampf(10.0 * delta, 0.0, 1.0))
	_last_speed = speed
	_update_springs(delta)
	if animation_player == null or _action_playing or transition == &"skid":
		return
	if transition == &"stop":
		return  # plays out to rest, unless steering starts again
	var want: StringName = &"idle"
	var jog_at := (walk_speed + sprint_speed) * 0.5
	var hysteresis := 0.15 if current == &"run" else -0.15
	if speed > jog_at - hysteresis and has_clip(&"run"):
		want = &"run"
	elif speed > 0.3 and has_clip(&"walk"):
		want = &"walk"
	if want != current and has_clip(want):
		# Keep the step phase when switching between walk and run.
		var phase := 0.0
		if current in [&"walk", &"run"] and want in [&"walk", &"run"]:
			phase = animation_player.current_animation_position / maxf(animation_player.current_animation_length, 0.001)
		animation_player.play(clips[want], blend_time)
		if phase > 0.0:
			animation_player.seek(phase * animation_player.current_animation_length)
		current = want
	match current:
		&"walk": animation_player.speed_scale = maxf(speed / natural_speed.get(&"walk", walk_anim_speed), 0.2)
		&"run": animation_player.speed_scale = maxf(speed / natural_speed.get(&"run", run_anim_speed), 0.4)
		_: animation_player.speed_scale = 1.0


## Lean into acceleration (pivoting at the feet) and stretch with it, both on
## springs so they ease in and wobble back. Volume is kept: taller is thinner.
func _update_springs(delta: float) -> void:
	var w := TAU * spring_hz
	var lean_target := clampf(_accel * accel_lean_per_ms2, -max_accel_lean, max_accel_lean)
	_lean_vel += (w * w * (lean_target - _lean) - 2.0 * spring_damping * w * _lean_vel) * delta
	_lean += _lean_vel * delta
	var stretch_target := clampf(_accel * stretch_per_ms2, -max_stretch, max_stretch)
	_stretch_vel += (w * w * (stretch_target - _stretch) - 2.0 * spring_damping * w * _stretch_vel) * delta
	_stretch = clampf(_stretch + _stretch_vel * delta, -max_stretch * 1.5, max_stretch * 1.5)
	rotation.x = deg_to_rad(-_lean)
	var k := 1.0 + _stretch
	scale = Vector3(1.0 / sqrt(k), k, 1.0 / sqrt(k))


func motion_event(event: StringName) -> void:
	match event:
		&"start", &"start_sprint":
			# Dip first, then the acceleration stretches him up and away.
			_stretch_vel -= sprint_start_dip if event == &"start_sprint" else start_dip
			if transition == &"stop":
				_end_transition()
		&"stop":
			# A hard stop from a run skids and settles; slower ones just ease.
			if not (_last_speed > hard_stop_speed and _play_transition(&"stop", 0.1)) and transition == &"skid":
				_end_transition()
		&"skid":
			_play_transition(&"skid", 0.08)
		&"pivot":
			_stretch_vel += pivot_push
			if transition == &"skid":
				_end_transition()


func _play_transition(clip: StringName, blend: float) -> bool:
	if animation_player == null or _action_playing or not has_clip(clip):
		return false
	animation_player.speed_scale = 1.0
	animation_player.play(clips[clip], blend)
	current = clip
	transition = clip
	return true


func _end_transition() -> void:
	transition = &""
	current = &""  # locomotion picks the clip again


func _on_animation_finished(_clip: StringName) -> void:
	_action_playing = false
	if transition == &"stop":
		_end_transition()


func play_action(action: StringName) -> bool:
	if animation_player == null or not has_clip(action):
		return false
	animation_player.speed_scale = 1.0
	animation_player.play(clips[action], blend_time)
	current = action
	transition = &""
	_action_playing = true
	return true
