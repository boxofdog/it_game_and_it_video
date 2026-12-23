class_name VoidStash
extends Node3D
## The Imp's pick-up button (a child of his CharacterMotor): there's no
## inventory yet, so whatever he picks up goes into the void he's made of and
## is gone (owner's brief).
##
## - An Item is shoved into a random spot on his face, front (pointy) end
##   first, as far as his arm goes; his face sucks in the rest (`stuff`).
## - He swallows a large item whole as a blanket of void (VoidBlanket).
##
## He's `frozen` (and `busy`) meanwhile. Going limp partway through drops the
## item.

signal stashed(item_id: StringName)

## How far off its near side a large item can be (metres).
@export var large_reach := 0.55
## Seconds to bring the item up under his face, to shove it in, to hold it
## there, for his face to suck in the rest, and to settle.
@export var raise_time := 0.32
@export var shove_time := 0.12
@export var hold_time := 0.16
@export var suck_time := 0.55
@export var settle_time := 0.3
## Where on his face: degrees either side of his nose, and lowest and highest.
@export var spot_across := 48.0
@export var spot_up := Vector2(-22.0, 16.0)
## He turns to show his face, if need be, to within this of the camera (degrees).
@export var show_within := 45.0
## How hard the shove knocks his head (metres), and how far what's left
## waggles as it's sucked in (degrees) and how fast (Hz).
@export var knock := 0.05
@export var waggle := 16.0
@export var waggle_hz := 7.0

var busy := false
## Where on his face the last item went (see StuffPose.spot; for tests).
var spot := Vector3.BACK
var blanket: VoidBlanket

var _motor: CharacterMotor
var _head: VoidHead
var _item: Item
var _pose: StuffPose
var _was := Transform3D()
var _t := 0.0
var _shoved := false
var _grip := 0.0  # how far from its front end his fist has it
var _deep := 0.0  # how far in the shove got it, and which way out it points
var _out := Vector3.BACK
var _yaw := 0.0
var _turn := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_motor = get_parent() as CharacterMotor
	_head = _motor.get_node_or_null(^"VoidHead") as VoidHead
	blanket = VoidBlanket.new()
	blanket.name = "Blanket"
	add_child(blanket)
	blanket.setup(_motor, _head)
	blanket.swallowed.connect(stashed.emit)
	blanket.finished.connect(func() -> void: busy = false)


## The pick-up button: what's nearest, small or large. False if there's
## nothing in reach or he can't now.
func pick_up() -> bool:
	if busy or not _motor.hands.can_act() or not _motor.is_on_floor():
		return false
	var item := _motor.hands.nearest_item()
	if item:
		return stuff(item)
	var grid := get_tree().get_first_node_in_group(&"world_grid") as WorldGrid
	var id := grid.objects.nearest_large(_motor.global_position, large_reach + _motor.girth()) if grid else ""
	if id == "":
		return false
	busy = blanket.engulf(id)
	return busy


## Shoot off as a wisp (VoidBlanket.shoot): false if he can't.
func wisp() -> bool:
	if busy:
		return false
	busy = blanket.shoot()
	return busy


## Stuff `item` into his face.
func stuff(item: Item) -> bool:
	var v := _motor.visual as GlbCharacterVisual
	if busy or v == null or v.guard == null or item.holder or not ItemRegistry.has(item.item_id):
		return false
	busy = true
	_motor.frozen = true
	_item = item
	_was = item.global_transform
	item.take(_motor.hands, self)
	item.global_transform = _was
	_t = 0.0
	_shoved = false
	_grip = 0.0
	var across := deg_to_rad(_rng.randf_range(-spot_across, spot_across))  # + to his left
	var up := deg_to_rad(_rng.randf_range(spot_up.x, spot_up.y))
	spot = Vector3(sin(across) * cos(up), sin(up), cos(across) * cos(up))
	var sk := v.get_skeleton()
	_pose = StuffPose.new()
	sk.add_child(_pose)
	sk.move_child(_pose, v.guard.get_index())
	_pose.setup(v.guard, spot)
	sk.skeleton_updated.connect(_place_item)
	# Round, just far enough to be seen doing it.
	var to_camera := CharacterVisual.camera_facing_yaw(get_viewport().get_camera_3d())
	var off := angle_difference(to_camera, _motor.facing_yaw)
	_yaw = _motor.facing_yaw
	_turn = clampf(off, -deg_to_rad(show_within), deg_to_rad(show_within)) - off
	return true


func _process(delta: float) -> void:
	if _pose == null:
		return
	if _motor.ragdoll.limp:
		_end()
		return
	_t += delta
	var up := smoothstep(0.0, 1.0, _t / raise_time)
	_motor.facing_yaw = _yaw + _turn * up
	var since := _t - raise_time
	if since >= 0.0 and not _shoved:
		_shoved = true
		_motor.visual.motion_event(&"bump", 0.6)
	var hit := since - shove_time * 0.6
	_pose.push = 1.0 - pow(1.0 - clampf(since / shove_time, 0.0, 1.0), 2.0)
	_pose.knock = knock * exp(-hit * 9.0) * cos(hit * 26.0) if hit > 0.0 else 0.0
	var sucking := _sucked()
	# His fist's job is done: it drops while his face gets on with it.
	_pose.let_go = smoothstep(0.1, 0.9, sucking)
	_pose.amount = up * (1.0 - smoothstep(0.0, 1.0, _after() / settle_time))
	_motor.visual.set(&"pull", -0.2 * sin(PI * minf(_t / raise_time, 1.0)))  # dips to get it
	if _item and sucking >= 1.0:
		_swallow()
	if _after() >= settle_time:
		_end()


## Seconds since it was all in.
func _after() -> float:
	return maxf(_t - raise_time - shove_time - hold_time - suck_time, 0.0)


## How far through sucking in the rest his face is (0..1).
func _sucked() -> float:
	return clampf((_t - raise_time - shove_time - hold_time) / suck_time, 0.0, 1.0)


func _swallow() -> void:
	var what := _item.item_id
	_item.queue_free()
	_item = null
	_motor.visual.motion_event(&"bump", 0.35)
	if _head:
		_head.burst(_spot_now(), 6, 2.0, 0.34, _facing_now())
	stashed.emit(what)


## With him as he's drawn: the item in his fist, its front end toward the spot
## (coming up off the ground to start), then sliding into his face by itself.
func _place_item() -> void:
	if _item == null or _pose == null:
		return
	var box := _item.box()
	var length := box.size.z
	var spot_at := _spot_now()
	var sk := _pose.get_skeleton()
	var fist := sk.global_transform * _pose.guard.fist(_pose.side)
	var sucking := _sucked()
	if _t < raise_time + shove_time + hold_time or _grip == 0.0:
		_out = fist - spot_at
		if _t <= raise_time or _grip == 0.0:
			_grip = minf(_out.length(), length * 0.85)
		_deep = _grip - _out.length()
		_out = _out.normalized()
	var facing := _facing_now()
	var out := _out
	if sucking > 0.0:
		# His face has it now: it swings out to stick straight out of him,
		# waggling as it goes in.
		out = _out.slerp(facing, 0.85 * smoothstep(0.0, 0.35, sucking))
		var wag := deg_to_rad(waggle) * sin(TAU * waggle_hz * suck_time * sucking) * smoothstep(0.0, 0.2, sucking)
		out = out.rotated(facing.cross(Vector3.UP).cross(facing).normalized(), wag)
	var deep := lerpf(_deep, length, sucking * (0.35 + 0.65 * sucking))
	_item.sink(spot_at, out, deep, _pose.guard.head_ball_radius() * 0.9)
	var up := clampf(_t / raise_time, 0.0, 1.0)
	if up < 1.0:
		# Into his fist first, then along with it.
		var turned := Basis(_was.basis.get_rotation_quaternion().slerp(_item.global_basis.get_rotation_quaternion(), smoothstep(0.0, 1.0, up)))
		var held := fist - turned * Vector3(box.get_center().x, box.get_center().y, box.position.z + _grip)
		_item.global_transform = Transform3D(turned, _was.origin.lerp(held, smoothstep(0.0, 0.5, up)))


func _spot_now() -> Vector3:
	return _pose.get_skeleton().global_transform * _pose.at


func _facing_now() -> Vector3:
	return (_pose.get_skeleton().global_basis * _pose.facing).normalized()


## Done, or cut short (what's left of the item drops).
func _end() -> void:
	var sk := _pose.get_skeleton()
	if sk:
		sk.skeleton_updated.disconnect(_place_item)
	_pose.guard.spare = ""
	_pose.queue_free()
	_pose = null
	_motor.visual.set(&"pull", 0.0)
	if _item:
		_item.release(_motor.get_parent())
		_item = null
	busy = false
	if not _motor.ragdoll.limp:
		_motor.frozen = false
