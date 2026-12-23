class_name VoidBuds
extends SkeletonModifier3D
## The Imp's own body drawn into a lump of void and out of it again (VoidBlanket
## draws the lump, round his trunk). Every part has its own place on the lump,
## where it joins his trunk: it buds there and pops out into a head or a limb,
## in turn, a little too big before it settles; going in, the same
## backwards. The black soaks through his clothes meanwhile. Runs last, over
## whatever he's doing, so limbs come out already in the pose he needs.

## The bones that bud, when each starts to and is done (0..1 of `whole`), and
## what pops at the end of it (his arms never stretch), how far past its size.
const PARTS: Array[Array] = [
	[&"head", 0.0, 0.55, &"head", 0.15],
	[&"upper_arm.L", 0.2, 0.66, &"hand.L", 0.55], [&"upper_arm.R", 0.3, 0.76, &"hand.R", 0.55],
	[&"thigh.L", 0.32, 0.8, &"foot.L", 0.4], [&"thigh.R", 0.42, 0.9, &"foot.R", 0.4]]
const SMALLEST := 0.02  # (a bone can't be nothing)

## How much of him there is: 0 the lump .. 1 all himself.
var whole := 1.0
## How small his trunk starts.
var least_trunk := 0.35
## From when (of `whole`) the black drains back up out of his clothes, and how
## high (metres) they reach, from under the hem of the smallest he gets to his
## neck.
var drain_from := 0.55
var clothes := Vector2(-0.05, 0.72)
## The middle of his trunk, this frame (world).
var middle := Vector3.ZERO

var _motor: CharacterMotor
var _head: VoidHead
var _hips := -1
var _middle := -1
var _worn: Array[MeshInstance3D] = []
var _soak: ShaderMaterial


func setup(motor: CharacterMotor, head: VoidHead) -> void:
	_motor = motor
	_head = head
	var sk := get_skeleton()
	_hips = sk.find_bone("hips")
	_middle = sk.find_bone("midsection")
	_soak = ShaderMaterial.new()
	_soak.shader = preload("res://shaders/void_soak.gdshader")
	for m: MeshInstance3D in sk.find_children("*", "MeshInstance3D", true, false):
		if m.name != &"Body":
			_worn.append(m)
	if head:
		_soak.set_shader_parameter("core", head.smoke_color)
		_soak.next_pass = head.outline_over()
	active = false


## Start (or stop) having a say in his shape.
func take(on: bool) -> void:
	active = on
	whole = 1.0
	if _head:
		_head.grown = 1.0
	_wear(null)


func _process_modification() -> void:
	var sk := get_skeleton()
	var legs := 0.0
	for part: Array in PARTS:
		var u := clampf(inverse_lerp(part[1], part[2], whole), 0.0, 1.0)
		var size := smoothstep(0.0, 1.0, u)
		_scale(sk, sk.find_bone(part[0]), size)
		_scale(sk, sk.find_bone(part[3]), 1.0 + part[4] * 1.7 * u * sin(PI * u))  # most two thirds of the way
		if part[0] == &"head" and _head:
			_head.grown = size
		elif String(part[0]).begins_with("thigh"):
			legs += size * 0.5
	var trunk := lerpf(least_trunk, 1.0, smoothstep(0.0, 0.5, whole))
	_scale(sk, _hips, trunk)
	# As far off the ground as his legs hold him.
	sk.set_bone_pose_position(_hips, sk.get_bone_pose_position(_hips) * Vector3(1.0, trunk * legs, 1.0))
	middle = sk.global_transform * sk.get_bone_global_pose(_middle).origin
	var black := 1.0 - clampf(inverse_lerp(drain_from, 1.0, whole), 0.0, 1.0)
	_soak.set_shader_parameter("level", _motor.global_position.y + lerpf(clothes.y, clothes.x, black))
	_wear(_soak if black > 0.0 else null)


func _scale(sk: Skeleton3D, bone: int, size: float) -> void:
	sk.set_bone_pose_scale(bone, sk.get_bone_pose_scale(bone) * maxf(size, SMALLEST))


func _wear(over: Material) -> void:
	for m in _worn:
		if m.material_overlay != over:
			m.material_overlay = over
