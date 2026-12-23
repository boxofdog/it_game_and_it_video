class_name VoidBlanket
extends Node3D
## The Imp swallowing a large item whole (owner's brief; VoidStash starts it):
## he gathers himself, bursts into a blanket of void that flies over the item
## and wraps right round it, crushes it down in a few violent bites, and pops
## back into himself where it stood. The blanket is one mesh moved between those
## shapes on the GPU (shaders/void_blanket.gdshaderinc); this times it.
##
## The item leaves the world (WorldObjects) once it's wrapped up. Going limp
## partway through puts him straight back.

signal swallowed(item_id: StringName)
signal finished

const SHADER := preload("res://shaders/void_blanket.gdshader")
const RIM_SHADER := preload("res://shaders/void_blanket_rim.gdshader")
const AROUND := 60  # the mesh: steps round it, and from its middle to its rim
const ACROSS := 28

## Seconds to crouch, fly over it, clap round it, bring what's left of it to a
## ball, and take his own shape again; and until he can move after that.
@export var gather_time := 0.14
@export var fly_time := 0.24
@export var wrap_time := 0.2
@export var ball_time := 0.12
@export var shape_time := 0.09
@export var recover_time := 0.3
## The bites: seconds into the crushing of each, and how much of the item is
## left after it (0..1 of its size); then the ball it all ends as (metres).
@export var bites: Array[Vector2] = [Vector2(0.1, 0.86), Vector2(0.28, 0.68), Vector2(0.42, 0.54), Vector2(0.54, 0.36)]
@export var crush_time := 0.66
@export var ball_size := 0.13
## How much a bite squeezes it one way (it bulges the others) and buckles it,
## how far it throws the lump over (radians), and how fast all that dies away
## (per second).
@export var bite_squeeze := 0.5
@export var bite_lumps := 0.4
@export var bite_rock := 0.32
@export var bite_calm := 7.0
## Popping back: how far he springs out of shape, how fast he wobbles (Hz) and
## settles (per second).
@export var pop := 0.42
@export var pop_hz := 3.4
@export var pop_calm := 6.5

enum Phase { NONE, GATHER, FLY, WRAP, CRUSH, BALL, SHAPE, POPPED }

var phase := Phase.NONE
## How far through the phase he is, in seconds.
var t := 0.0

var _motor: CharacterMotor
var _head: VoidHead
var _grid: WorldGrid
var _id := ""
var _box := AABB()
var _mesh: MeshInstance3D
var _mats: Array[ShaderMaterial] = []
var _from := Vector3.ZERO
var _yaw := 0.0
var _turn := 0.0
var _bitten := 0
var _left := 1.0
var _calm := 0.0
var _rock := Vector2.ZERO
var _squeeze := Vector3.ONE
var _rng := RandomNumberGenerator.new()


func setup(motor: CharacterMotor, head: VoidHead) -> void:
	_motor = motor
	_head = head


## Swallow the large item `id` (WorldObjects): false if he can't.
func engulf(id: String) -> bool:
	_grid = get_tree().get_first_node_in_group(&"world_grid") as WorldGrid
	var body := _grid.objects.body(id) if _grid else null
	if phase != Phase.NONE or body == null or _motor.visual == null:
		return false
	if WorldObjects.item_id_for_kind(_grid.objects.kind_of(id)) == &"":
		return false
	_id = id
	_box = WorldObjects.bounds(body)
	_from = _motor.global_position
	var to := _middle() - _from
	_yaw = _motor.facing_yaw
	_turn = angle_difference(_yaw, atan2(-to.x, -to.z))
	_motor.frozen = true
	_go(Phase.GATHER)
	return true


func _go(next: Phase) -> void:
	phase = next
	t = 0.0


func _middle() -> Vector3:
	return _box.get_center()


func _process(delta: float) -> void:
	if phase == Phase.NONE:
		return
	if _motor.ragdoll.limp:
		_be_himself()
		_finish()
		return
	t += delta
	match phase:
		Phase.GATHER:
			var u := smoothstep(0.0, 1.0, t / gather_time)
			_motor.facing_yaw = _yaw + _turn * u
			_motor.visual.set(&"pull", -0.3 * u)
			if t >= gather_time:
				_become_blanket()
				_go(Phase.FLY)
		Phase.FLY:
			_fly(clampf(t / fly_time, 0.0, 1.0))
			if t >= fly_time:
				_go(Phase.WRAP)
		Phase.WRAP:
			var u := clampf(t / wrap_time, 0.0, 1.0)
			_tell(&"wrapped", u * u)
			if t >= wrap_time:
				_take_it()
		Phase.CRUSH:
			_crush(delta)
			if t >= crush_time:
				_go(Phase.BALL)
		Phase.BALL:
			_crush(delta)
			var u := smoothstep(0.0, 1.0, t / ball_time)
			_shape_item(_left, u)
			if t >= ball_time:
				_tell(&"opened", 0.0)
				_tell(&"figure_at", _motor.global_position)
				_go(Phase.SHAPE)
		Phase.SHAPE:
			var u := clampf(t / shape_time, 0.0, 1.0)
			_tell(&"wrapped", 1.0 - u)
			_tell(&"figure_tall", 1.0 + pop * u)
			_motor.visual.set(&"pull", pop * u)  # out of sight, so he's as stretched when he shows
			if t >= shape_time:
				_be_himself()
				if _head:
					_head.burst(_motor.global_position + Vector3.UP * 0.6, 14, 4.2, 0.42)
				_go(Phase.POPPED)
		Phase.POPPED:
			_motor.visual.set(&"pull", pop * exp(-pop_calm * t) * cos(TAU * pop_hz * t))
			if _motor.frozen and t >= recover_time:
				_motor.frozen = false
			if t >= recover_time * 2.5:
				_finish()


## Up and over the item, spreading out, its far edge reared up like a wave.
func _fly(u: float) -> void:
	var out := 1.0 - (1.0 - u) * (1.0 - u)
	var from := _from + Vector3.UP * 0.8
	var top := Vector3(_middle().x, _box.end.y + 0.42, _middle().z)
	_tell(&"opened", out)
	_tell(&"over", from.lerp(top, out) + Vector3.UP * 0.35 * sin(PI * u))
	_tell(&"reared", lerpf(1.1, -0.25, u * u))


## The item's gone from the world: he's where it was.
func _take_it() -> void:
	var base := Vector3(_middle().x, _box.position.y, _middle().z)
	var item_id := WorldObjects.item_id_for_kind(_grid.objects.kind_of(_id))
	if item_id == &"" or not _grid.objects.remove(_id):
		# Someone else took it while the blanket was closing.
		_be_himself()
		_finish()
		return
	_motor.teleport(base)
	_bitten = 0
	_left = 1.0
	_calm = 0.0
	_bite(0.5)
	_go(Phase.CRUSH)
	swallowed.emit(item_id)


## Bite by bite, smaller each time, thrown about.
func _crush(delta: float) -> void:
	_calm += delta
	while _bitten < bites.size() and phase == Phase.CRUSH and t >= bites[_bitten].x:
		_bitten += 1
		_bite(1.0)
	var goal := bites[_bitten - 1].y if _bitten > 0 else 1.0
	_left = lerpf(_left, goal, 1.0 - exp(-32.0 * delta))
	var fade := exp(-bite_calm * _calm)
	_tell(&"lumps", bite_lumps * fade)
	_tell(&"rock", _rock * fade * cos(_calm * 30.0))
	_shape_item(_left, 0.0)


func _bite(strength: float) -> void:
	_calm = 0.0
	_rock = Vector2.from_angle(_rng.randf() * TAU) * bite_rock * strength
	_squeeze = Vector3.ONE * (1.0 + bite_squeeze * 0.4 * strength)
	_squeeze[(_bitten * 2) % 3] = 1.0 - bite_squeeze * strength
	_tell(&"seed", _rng.randf() * 10.0)
	if _head:
		_head.burst(_middle(), int(5 * strength), 3.6, 0.42)


## What's left of it, `u` of the way from its own box to a ball at his middle.
func _shape_item(left: float, u: float) -> void:
	var half := _box.size * 0.5 * left * Vector3.ONE.lerp(_squeeze, exp(-bite_calm * _calm))
	var ball := Vector3.ONE * ball_size
	_tell(&"item_half", half.lerp(ball, u))
	_tell(&"rounded", lerpf(0.55 * (1.0 - left), 1.0, u))
	var middle := _middle()
	middle.y = lerpf(_box.position.y + half.y, _box.position.y + 0.55, u)
	_tell(&"item_at", middle)


func _become_blanket() -> void:
	if _mesh == null:
		_make_mesh()
	var to := _middle() - _from
	_tell(&"way", Vector2(to.x, to.z).normalized())
	_tell(&"figure_at", _from)
	_tell(&"figure_tall", 0.75)
	_tell(&"reach", maxf(_box.size.x, _box.size.z) * 0.5 + _box.size.y * 0.75)
	_tell(&"ground", _box.position.y)
	_tell(&"wrapped", 0.0)
	_tell(&"lumps", 0.0)
	_tell(&"rock", Vector2.ZERO)
	_squeeze = Vector3.ONE
	_shape_item(1.0, 0.0)
	_fly(0.0)
	_mesh.visible = true
	_motor.visual.visible = false
	if _head:
		if _head.hair:
			_head.hair.visible = false
		_head.burst(_from + Vector3.UP * 0.6, 10, 2.6, 0.5)


func _be_himself() -> void:
	if _mesh:
		_mesh.visible = false
	_motor.visual.visible = true
	if _head and _head.hair:
		_head.hair.visible = true


func _finish() -> void:
	_motor.visual.set(&"pull", 0.0)
	phase = Phase.NONE
	if not _motor.ragdoll.limp:
		_motor.frozen = false
	finished.emit()


func _tell(what: StringName, value: Variant) -> void:
	for m in _mats:
		m.set_shader_parameter(what, value)


## The disc (see the shader), its black and its outline.
func _make_mesh() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in ACROSS + 1:
		for i in AROUND + 1:
			st.set_uv(Vector2(float(i) / AROUND, float(j) / ACROSS))
			st.add_vertex(Vector3(i, j, 0.0))
	for j in ACROSS:
		for i in AROUND:
			var a := j * (AROUND + 1) + i
			for k: int in [a, a + 1, a + AROUND + 1, a + 1, a + AROUND + 2, a + AROUND + 1]:
				st.add_index(k)
	var black := ShaderMaterial.new()
	black.shader = SHADER
	_mats = [black]
	for ring: Vector2 in [Vector2(1.0, 1.0), Vector2(2.0, 0.6), Vector2(3.0, 0.25)]:
		var rim := ShaderMaterial.new()
		rim.shader = RIM_SHADER
		rim.set_shader_parameter("grow", ring.x)
		rim.set_shader_parameter("solid", ring.y)
		_mats[-1].next_pass = rim
		_mats.append(rim)
	if _head:
		black.set_shader_parameter("core", _head.smoke_color)
		_tell(&"edge", _head.smoke_rim)
		_tell(&"color", _head.smoke_rim)
	_mesh = MeshInstance3D.new()
	_mesh.name = "Sheet"
	_mesh.mesh = st.commit()
	_mesh.material_override = black
	_mesh.top_level = true
	_mesh.custom_aabb = AABB(Vector3(-1e4, -1e4, -1e4), Vector3(2e4, 2e4, 2e4))
	_mesh.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_mesh)
	_mesh.global_transform = Transform3D.IDENTITY
