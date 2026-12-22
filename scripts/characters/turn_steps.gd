class_name TurnSteps
extends SkeletonModifier3D
## Little steps whenever the body turns where it stands, whoever turned it and
## whatever clip is playing. It watches how far the body has really turned
## since a foot last landed, so nothing that sets a facing has to ask for them.
## The steps are the rig's own `turn_step` clip (left foot, then right) laid
## over the current pose. Hanging in the air, the feet are left alone.
## Runs first, so arms, balance and stair contacts treat them as part of the clip.

## Degrees the feet may be left behind before they step. A brisk turn is seen
## coming `lead` seconds ahead, so the first foot is up as the body sets off.
var step_after := 12.0
var lead := 0.15
## Seconds the steps take to blend in and out.
var fade := 0.06
## Turning more than this in one tick (degrees) is being put down facing
## another way, not a turn.
var snap := 45.0
## A pose whose lower foot is this far off the ground (m) is hanging.
var hanging := 0.05

var stepping := false
## Steps begun so far, a left and a right each (for tests and tuning).
var pairs := 0

var _clip: Animation
var _bones: Array = []  # [bone, rotation track, position track, whether it's below the waist]
var _feet: Array[int] = []
var _foot_rest := 0.0
var _t := 0.0
var _twist := 0.0  # radians turned since the left foot landed
var _weight := 0.0
var _upper := 1.0  # how much of the clip's arms and chest shows


func setup(clip: Animation) -> void:
	_clip = clip
	var sk := get_skeleton()
	if clip == null or sk == null:
		return
	for bone in sk.get_bone_count():
		var bone_name := sk.get_bone_name(bone)
		var rot := -1
		var pos := -1
		for track in clip.get_track_count():
			if clip.track_get_path(track).get_concatenated_subnames() == bone_name:
				match clip.track_get_type(track):
					Animation.TYPE_ROTATION_3D: rot = track
					Animation.TYPE_POSITION_3D: pos = track
		var foot := bone_name.begins_with("foot")
		if foot:
			_feet.append(bone)
			_foot_rest = sk.get_bone_global_rest(bone).origin.y
		if rot >= 0 or pos >= 0:
			_bones.append([bone, rot, pos, foot or bone_name == "hips" or bone_name.begins_with("thigh") or bone_name.begins_with("shin")])


## Every physics frame: radians `turned` since the last, whether the body is
## `standing` (on the ground, going nowhere, in no move with footwork of its
## own), and whether an action or his powers have the arms (`busy`). True as a
## pair begins.
func update(turned: float, standing: bool, busy: bool, delta: float) -> bool:
	var began := false
	if not standing or _clip == null or absf(turned) > deg_to_rad(snap):
		stepping = false
		_twist = 0.0
	else:
		_twist += turned
		var due := absf(_twist + turned / delta * lead) > deg_to_rad(step_after)
		if stepping:
			var landed := _clip.length * 0.5
			if _t < landed and _t + delta >= landed:
				_twist = 0.0
			_t += delta
		if due and (not stepping or _t >= _clip.length):
			_t = fmod(_t, _clip.length) if stepping else 0.0
			stepping = true
			began = true
			pairs += 1
		elif stepping and _t >= _clip.length:
			stepping = false
	_weight = move_toward(_weight, 1.0 if stepping else 0.0, delta / fade)
	_upper = move_toward(_upper, 0.0 if busy else 1.0, delta / fade)
	return began


func _process_modification() -> void:
	var sk := get_skeleton()
	if _weight <= 0.0 or sk == null:
		return
	var lowest := INF
	for foot in _feet:
		lowest = minf(lowest, sk.get_bone_global_pose(foot).origin.y - _foot_rest)
	if lowest > hanging and not _feet.is_empty():
		return
	var at := minf(_t, _clip.length)
	for b: Array in _bones:
		var bone: int = b[0]
		var w: float = _weight if b[3] else _weight * _upper
		var rest := sk.get_bone_rest(bone)
		if b[1] >= 0:
			var step := rest.basis.get_rotation_quaternion().inverse() * _clip.rotation_track_interpolate(b[1], at)
			sk.set_bone_pose_rotation(bone, sk.get_bone_pose_rotation(bone) * Quaternion.IDENTITY.slerp(step, w))
		if b[2] >= 0:
			sk.set_bone_pose_position(bone, sk.get_bone_pose_position(bone) + (_clip.position_track_interpolate(b[2], at) - rest.origin) * w)
