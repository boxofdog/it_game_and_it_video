class_name Pocket
extends Node3D
## A villager's pick-up button (its CharacterMotor's child "Stash", as the
## Imp's is a VoidStash): it steps up to the nearest Item, bends down, picks it
## up and stuffs it in the pocket on its right hip (the "pocket" clip; owner's
## brief). There's no inventory yet, so in there it's gone. A large item
## shrinks down to fit its hand first.
##
## It's `busy` meanwhile, and `frozen` once it bends. Going limp partway
## through drops the item.

signal stashed(item_id: StringName)

const CLIP := &"pocket"
const TORSO := ["hips", "belly", "bum", "spine", "chest"]
## The clip's frames (30 a second; see the rig script): its fist closing on the
## item, bringing it round to the pocket, each shove down into it, and its end.
const GRAB := Vector2(9.0, 13.0)
const BRING := Vector2(16.0, 30.0)
const SHOVES: Array[Vector2] = [Vector2(30.0, 35.0), Vector2(38.0, 43.0), Vector2(46.0, 51.0)]
const END := 66.0

@export var speed := 1.0
## Where its fist comes down: metres to its right and ahead.
@export var fist_down := Vector2(0.24, 0.27)
## How high its pocket is (metres, standing), and how much of an item fits in
## before the rest just shortens (so it can't come out of the coat).
@export var pocket_height := 0.27
@export var room := 0.15
## Seconds it gives itself to get to the item before reaching for it anyway.
@export var patience := 1.5
## How far off its near side a large item can be, how big it ends up, and how
## long it takes to shrink (metres, seconds).
@export var large_reach := 0.55
@export var small_size := 0.17
@export var shrink_time := 0.35

var busy := false

var _motor: CharacterMotor
var _item: Item
var _sk: Skeleton3D
var _was := Transform3D()
var _held := false
var _shrinking := false
var _frame := -1.0  # of the clip; below 0 it's still on its way
var _waited := 0.0
var _yaw := 0.0  # which way it'll face
var _from := 0.0
var _pocket := Vector3.INF  # in the hips' space
var _out := Vector3.UP  # which way the item sticks out of it (the skeleton's space)


func _ready() -> void:
	_motor = get_parent() as CharacterMotor


## The pick-up button: false if there's nothing in reach or it can't now.
func pick_up() -> bool:
	if busy or not _motor.hands.can_act() or not _motor.is_on_floor():
		return false
	var v := _motor.visual as GlbCharacterVisual
	if v == null or v.guard == null or not v.has_clip(CLIP):
		return false
	var item := _motor.hands.nearest_item()
	if item == null:
		item = _shrink_nearest()
	if item == null or not ItemRegistry.has(item.item_id):
		return false
	busy = true
	_item = item
	_sk = v.get_skeleton()
	_held = false
	_frame = -1.0
	_waited = 0.0
	if _shrinking:
		_motor.face(item.global_position)
	else:
		_set_off()
	return true


## The nearest large item in reach, out of the world and shrinking down where
## it stood into something it can hold (null if there's none).
func _shrink_nearest() -> Item:
	var grid := get_tree().get_first_node_in_group(&"world_grid") as WorldGrid
	var id := grid.objects.nearest_large(_motor.global_position, large_reach + _motor.girth()) if grid else ""
	if id == "":
		return null
	var body := grid.objects.body(id)
	var around := WorldObjects.bounds(body)
	var base := Vector3(around.get_center().x, around.position.y, around.get_center().z)
	var small := small_size / around.get_longest_axis_size()
	var item := Item.new()
	item.item_id = WorldObjects.item_id_for_kind(grid.objects.kind_of(id))
	item.freeze = true
	# Its back to whoever's picking it up, held by that side, low down.
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = around.size * small
	shape.position.y = shape.shape.size.y * 0.5
	item.add_child(shape)
	item.grip = Vector3(0.0, 0.045, shape.shape.size.z * 0.5 + 0.03)
	_motor.get_parent().add_child(item)
	var to := base - _motor.global_position
	item.global_transform = Transform3D(Basis(Vector3.UP, atan2(-to.x, -to.z)), base)
	var model := Node3D.new()
	item.add_child(model)
	for mesh: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		var copy := mesh.duplicate() as MeshInstance3D
		model.add_child(copy)
		copy.global_transform = mesh.global_transform
	grid.objects.remove(id)
	_shrinking = true
	var shrink := item.create_tween()
	shrink.tween_property(model, "scale", Vector3.ONE * small, shrink_time).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	shrink.tween_callback(func() -> void:
		_shrinking = false
		if _item == item:
			_set_off())
	return item


## Over to it.
func _set_off() -> void:
	# Where to stand for it to be right under its fist.
	var to := _item.global_transform * _item.grip - _motor.global_position
	var walk := sqrt(maxf(to.x * to.x + to.z * to.z - fist_down.x * fist_down.x, 0.0)) - fist_down.y
	_yaw = atan2(-to.x, -to.z) + atan2(fist_down.x, fist_down.y + maxf(walk, 0.0))
	if walk > 0.05:
		_motor.errand = _motor.global_position + _ahead() * walk


func _ahead() -> Vector3:
	return Basis(Vector3.UP, _yaw) * Vector3.FORWARD


func _physics_process(delta: float) -> void:
	if not busy or _frame >= 0.0:
		return
	if not _motor.hands.can_act() or not is_instance_valid(_item) or _item.holder:
		_item = null  # knocked over, or someone else has it
		_end()
		return
	if _shrinking:
		return
	_waited += delta
	if _motor.errand is Vector3:
		var left: Vector3 = _motor.errand - _motor.global_position
		if Vector2(left.x, left.z).length() > 0.05 and _waited < patience:
			return
		_motor.errand = null
	if absf(angle_difference(_motor.facing_yaw, _yaw)) > deg_to_rad(12.0) and _waited < patience:
		_motor.face(_motor.global_position + _ahead())
		return
	_motor.frozen = true
	_motor.visual.play_action(CLIP, speed)
	_from = _motor.facing_yaw
	_frame = 0.0
	_sk.skeleton_updated.connect(_place_item)


func _process(delta: float) -> void:
	if _frame < 0.0:
		return
	if _motor.ragdoll.limp:
		_end()
		return
	_frame += delta * speed * 30.0
	_motor.facing_yaw = lerp_angle(_from, _yaw, smoothstep(0.0, GRAB.x, _frame))
	if _item and not _held and _frame >= GRAB.x:
		_held = true
		_was = _item.global_transform
		_item.take(_motor.hands, self)
		_item.global_transform = _was
	if _item and _frame >= SHOVES[-1].y:
		var what := _item.item_id
		_item.queue_free()
		_item = null
		stashed.emit(what)
	if _frame >= END:
		_end()


## With it as it's drawn: the item in its fist, turned to point into the
## pocket, then going in a shove at a time.
func _place_item() -> void:
	if _item == null or not _held:
		return
	var fist := _sk.global_transform * (_motor.visual as GlbCharacterVisual).guard.fist("R")
	var mouth := _sk.global_transform * (_sk.get_bone_global_pose(_sk.find_bone("hips")) * _pocket_mouth())
	var box := _item.box()
	if _frame >= SHOVES[0].x:
		var deep := 0.0
		for shove in SHOVES:
			deep += box.size.z / SHOVES.size() * smoothstep(shove.x, shove.y, _frame)
		_item.sink(mouth, (_sk.global_basis * _out).normalized(), deep, room)
		return
	var out := fist - mouth
	_out = (_sk.global_basis.inverse() * out).normalized()
	var u := smoothstep(BRING.x, BRING.y, _frame)
	var b := Basis(_was.basis.get_rotation_quaternion().slerp(Basis.looking_at(-out, Vector3.FORWARD).get_rotation_quaternion(), u))
	var middle := box.get_center()
	var hold := _item.grip.lerp(Vector3(middle.x, middle.y, box.position.z + out.length()), u)
	_item.global_transform = Transform3D(b, _was.origin.lerp(fist - b * hold, smoothstep(GRAB.x, GRAB.y, _frame)))


## The outermost bit of its right side at pocket height, off the model itself,
## so it's on the coat whatever shape that is.
func _pocket_mouth() -> Vector3:
	if _pocket == Vector3.INF:
		var best := Vector3(-0.15, pocket_height, 0.0)
		var skin := SkinFit.points_by_bone(_sk)
		for bone: int in skin:
			if not TORSO.any(func(part: String) -> bool: return _sk.get_bone_name(bone).begins_with(part)):
				continue
			for p: Vector3 in skin[bone]:
				if absf(p.y - pocket_height) < 0.03 and absf(p.z) < 0.06 and p.x < best.x:
					best = p
		_pocket = _sk.get_bone_global_rest(_sk.find_bone("hips")).affine_inverse() * best
	return _pocket


## Done, or cut short (the item drops).
func _end() -> void:
	if _sk and _sk.skeleton_updated.is_connected(_place_item):
		_sk.skeleton_updated.disconnect(_place_item)
	if _item and _held:
		_item.release(_motor.get_parent())
	_item = null
	busy = false
	_motor.errand = null
	if _frame >= 0.0 and not _motor.ragdoll.limp:
		_motor.frozen = false
	_frame = -1.0
