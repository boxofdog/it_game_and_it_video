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
##   They are looped and cross-faded; walk/run playback speed follows
##   the character's real speed so feet don't slide.
## - Attachment points: empties named attach_head etc. parented to bones, or
##   else they are made from bones named head (neck end) / hand.L / hand.R /
##   chest. Without an attach_head empty, hats go on top of the mesh.

const BONE_ATTACHMENTS := {
	"head": ATTACH_NECK,
	"handl": ATTACH_HAND_L,
	"handr": ATTACH_HAND_R,
	"chest": ATTACH_BODY,
}
const LOCOMOTION := [&"idle", &"walk", &"run"]

## Yaw added so Blender's Front view becomes the character's front.
@export var facing_offset_degrees: float = 180.0
@export var blend_time: float = 0.2
## Ground speed (m/s) at which the walk/run animations look right at 1x.
@export var walk_anim_speed: float = 4.0
@export var run_anim_speed: float = 7.0

var animation_player: AnimationPlayer
## Maps our names (idle, walk, run, or any action) to the clip's real name.
var clips: Dictionary = {}
var current: StringName = &""
var _action_playing := false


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
	var players := find_children("*", "AnimationPlayer", true, false)
	animation_player = players.front() if not players.is_empty() else null
	if animation_player:
		_index_clips()
		animation_player.animation_finished.connect(func(_n): _action_playing = false)
	_add_bone_attachments()


func _index_clips() -> void:
	for full in animation_player.get_animation_list():
		var key := StringName(String(full).get_slice("|", String(full).get_slice_count("|") - 1).to_lower())
		clips[key] = full
		if key in LOCOMOTION:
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


func has_clip(clip: StringName) -> bool:
	return clips.has(clip)


func update_locomotion(speed: float, walk_speed: float, _sprint_speed: float, _delta: float) -> void:
	if animation_player == null or _action_playing:
		return
	var want: StringName = &"idle"
	if speed > walk_speed * 1.15 and has_clip(&"run"):
		want = &"run"
	elif speed > 0.3 and has_clip(&"walk"):
		want = &"walk"
	if want != current and has_clip(want):
		animation_player.play(clips[want], blend_time)
		current = want
	match current:
		&"walk": animation_player.speed_scale = maxf(speed / walk_anim_speed, 0.4)
		&"run": animation_player.speed_scale = maxf(speed / run_anim_speed, 0.6)
		_: animation_player.speed_scale = 1.0


func play_action(action: StringName) -> bool:
	if animation_player == null or not has_clip(action):
		return false
	animation_player.speed_scale = 1.0
	animation_player.play(clips[action], blend_time)
	current = action
	_action_playing = true
	return true
