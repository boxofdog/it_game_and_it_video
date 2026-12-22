class_name CharacterVisual
extends Node3D
## Base class for a character's appearance. The motor only ever talks to a
## visual through these methods, so any look (placeholder shapes, a Blockbench
## or Blender .glb) can be swapped in without touching gameplay.
##
## Conventions (see assets/models/README.md): origin at the feet, facing -Z,
## 1 unit = 1 m. Attachment points are Node3D/Marker3D children (anywhere in
## the visual) whose names match the ATTACH_* constants.

const ATTACH_HEAD := &"attach_head"      # top of the head: hats, hoods, antlers
const ATTACH_NECK := &"attach_neck"      # base of the head: modular heads mount here
const ATTACH_FACE := &"attach_face"      # front of the face: masks, glasses
const ATTACH_HAND_L := &"attach_hand_l"
const ATTACH_HAND_R := &"attach_hand_r"  # held items
const ATTACH_BACK := &"attach_back"      # backpacks, capes
const ATTACH_BODY := &"attach_body"      # chest: badges, cult sigils
const ATTACH_POINTS: Array[StringName] = [ATTACH_HEAD, ATTACH_NECK, ATTACH_FACE, ATTACH_HAND_L, ATTACH_HAND_R, ATTACH_BACK, ATTACH_BODY]
## Fist ball geometry (skeleton space, metres), shared by Balance and StairContacts
## (HeadGuard measures the fist itself, and falls back on this).
const FIST_OFFSET := 0.072
const FIST_RADIUS := 0.08

## Blinks the eyes of any mesh with a "blink" shape, if the visual made one.
var blinker: Blinker
## Direction toward the drop during a sustained one-foot balance.
var ledge_direction := Vector3.ZERO
## How far short of a cliff's lip its middle stops (metres): its collision's
## widest reach, set by the motor. Ledge stances step on from there.
var lip_distance := 0.35
## The pace (m/s) he's being asked for right now (the stick), set by the motor
## before update_locomotion; -1 if unknown. A slow pace asked for picks a
## careful gait; easing through it on the way up or down doesn't.
var intended_speed := -1.0
## How much he's spinning round and round, 0..1 (set by the motor).
var spin := 0.0
## A world point he's holding with his powers (EntityPlacer sets it while
## something is being placed), or null. Visuals that can, reach out to it.
var channel_target = null
## Set by the motor each physics frame: on the ground and in no move with
## footwork of its own (a slide, a shake, a skid or pivot).
var standing := true
var _attachments: Dictionary = {}
var _attachments_indexed := false
var _skeleton: Skeleton3D
var _skeleton_searched := false


func set_facing(yaw: float) -> void:
	rotation.y = yaw


## Called every physics frame with the character's ground speed (m/s).
## Override to drive animations.
func update_locomotion(_speed: float, _walk_speed: float, _sprint_speed: float, _delta: float) -> void:
	pass


## Called every physics frame before update_locomotion with the incline of the
## ground along the direction of travel (rise over run, + uphill), whether he
## is on stairs and the tread profile within reach.
func update_ground(_incline: float, _on_stairs: bool, _run: WorldGrid.StairRun, _delta: float) -> void:
	pass


## +1 left, -1 right. An empty plane means the shoulder is clear.
func set_side_contact(_side: int, _wall: Plane, _delta: float) -> void:
	pass


## Fraction of the way from the shoreline to drowning depth.
func set_immersion(_depth: float) -> void:
	pass


## Bump and teeter are visual reactions only. Bump amount is impact speed
## relative to sprint speed.
## Called by the motor at moments of motion: &"start" / &"start_sprint"
## (steering begins), &"stop" / &"hard_stop" (steering ends; hard after a long
## sprint), &"skid" (braking hard before a turnaround), &"pivot_left" /
## &"pivot_right" (turning round on one peg out of a skid) and &"ledge_pivot"
## (already on that peg) pass the full turn duration in seconds as `amount`. &"hairpin_left" /
## &"hairpin_right" (spinning round a tight turn on one peg, with a hop), &"scramble"
## (pushing off the other way once turned), &"trip" (onto his bottom from
## going downhill too fast; he slides), &"get_up" (once the slide stops),
## &"jostle" (a sudden reversal of direction), &"shake_off" (stopping to
## shake himself out after too many of those) and &"surge" (driving back up to
## speed after easing off; `amount` 0..1 says how big a speed-up).
func motion_event(_event: StringName, _amount := 1.0) -> void:
	pass


## Thrust a held item at `target` (a world point): a poke (see Stick). Only
## rigged visuals show it.
func poke(_target: Vector3) -> void:
	pass


## Pull face `key` (a face shape key: &"cheery", &"annoyed" or &"scowl")
## for `seconds`, easing in and out (an emote): false if this visual has no
## faces.
func pull_face(_key: StringName, _seconds: float) -> bool:
	return false


## Swat at `at` (a world point: an item poked at it), the arm sweeping along
## `across`: seconds till the hand meets it. Only rigged visuals show it.
func swat(_at: Vector3, _across: Vector3) -> float:
	return 0.0


## Point the head on its gimbal (within its limits), in degrees: + pitch looks
## down, + yaw to his left, + roll tips his head to his left. Zeros: ahead.
func set_head_look(_pitch_deg := 0.0, _yaw_deg := 0.0, _roll_deg := 0.0) -> void:
	pass


## Turn the head to look at a point in the world, as far as it can.
func look_at_point(_world: Vector3) -> void:
	pass


## Blink now (if this visual has eyes that blink; see Blinker).
func blink() -> void:
	if blinker:
		blinker.blink()


## Screw the eyes shut for `seconds` (a sneeze), then open them.
func close_eyes(seconds: float) -> void:
	if blinker:
		blinker.close_eyes(seconds)


## Play a one-off action (e.g. "pray", "talk", an idle fidget), or a looped
## one until stopped, at `speed` x its natural rate.
## Returns false if unsupported. `from` >= 0 starts that many seconds in,
## cut straight to (no blend: the caller is blending in its own pose).
func play_action(_action: StringName, _speed := 1.0, _from := -1.0, _then := &"") -> bool:
	return false


## Forget the follow-through springs' motion (after the body jumped into a
## new pose, say getting up), so they don't fling the head and arms.
func forget_motion() -> void:
	pass


## True while an action started by play_action is still playing.
func is_playing_action() -> bool:
	return false


## Cut the current action short; locomotion takes over again.
func stop_action() -> void:
	pass


func get_skeleton() -> Skeleton3D:
	if not _skeleton_searched:
		var found := find_children("*", "Skeleton3D", true, false)
		var sk: Skeleton3D = found.front() if not found.is_empty() else null
		if sk != null or is_node_ready():
			_skeleton = sk
			_skeleton_searched = true
		return sk
	return _skeleton if is_instance_valid(_skeleton) else null


## World position of the character's eyes (neck attachment + 0.3 m, or 1 m above feet).
func get_eye_position() -> Vector3:
	var neck := get_attachment(ATTACH_NECK)
	return neck.global_position + Vector3.UP * 0.3 if neck else global_position + Vector3.UP


## Yaw that turns a character to face `cam` (facing -Z toward the camera's +Z).
static func camera_facing_yaw(cam: Camera3D) -> float:
	var toward := cam.global_basis.z if cam else Vector3.BACK
	return atan2(-toward.x, -toward.z)


func get_attachment(point: StringName) -> Node3D:
	if not _attachments_indexed:
		_attachments_indexed = true
		_index_attachments(self)
	return _attachments.get(point)


## Put a part (hat, held item, modular head...) on an attachment point,
## replacing whatever was mounted there. Returns the part, or null if this
## visual has no such point. Pass null to just remove the current part.
func mount(point: StringName, scene: PackedScene) -> Node3D:
	var at := get_attachment(point)
	if at == null:
		return null
	for child in at.get_children():
		if child.has_meta(&"mounted_part"):
			child.queue_free()
			at.remove_child(child)
	if scene == null:
		return null
	var part := scene.instantiate() as Node3D
	part.set_meta(&"mounted_part", true)
	at.add_child(part)
	if blinker:
		blinker.refresh()  # an animal head with its own "blink" shape blinks too
	return part


func _index_attachments(node: Node) -> void:
	for child in node.get_children():
		if child is Node3D:
			var key := StringName(child.name.to_lower())
			if key in ATTACH_POINTS:
				_attachments[key] = child
		_index_attachments(child)
