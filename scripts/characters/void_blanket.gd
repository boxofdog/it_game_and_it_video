class_name VoidBlanket
extends Node3D
## The Imp out of his own shape, as void: a blanket that swallows a large item
## (`engulf`), or a wisp that shoots across the ground (`shoot`).
##
## His own body melts into either (VoidBuds): his limbs, then his head, are
## drawn into a lump round his trunk, and they bud and pop back out of a lump at
## the end.
##
## The Imp swallowing a large item whole (owner's brief; VoidStash starts it):
## the lump bursts into a blanket of void that flies over the item and wraps
## right round it, crushes it down in a few violent bites to a ball, and he
## pops back out of that where it stood. Lump, blanket and ball are one mesh
## moved between those shapes on the GPU (shaders/void_blanket.gdshaderinc);
## this times it.
##
## The item leaves the world (WorldObjects) once it's wrapped up. Going limp
## partway through puts him straight back.
##
## The wisp is the last of that, the ball, let loose. He melts in his stride if
## he's moving, and the lump curls up and is flung in a shallow arc (WispPath)
## trailing smoke, over rivers and up cliffs. It splashes into a pool, the blanket again, that slides on with what's left of
## its speed and is drawn up into the lump his head and limbs pop back out of.
## From a stand he rises straight up; the faster he was going, the more he
## leaps forward as he takes shape, already running (back bent, head ducked),
## to land in his stride.
##
## Shot at a house's door (HouseDoor) it splats on that instead and soaks in,
## the view dips to black as for any door (InteriorTransit), and the pool soaks
## out of the other side of the door, pours down it and over the doormat, wells
## up into a mound and he oozes up out of that.

signal swallowed(item_id: StringName)
signal finished

const SHADER := preload("res://shaders/void_blanket.gdshader")
const RIM_SHADER := preload("res://shaders/void_blanket_rim.gdshader")
const AROUND := 60  # the mesh: steps round it, and from its middle to its rim
const ACROSS := 28

## Seconds to melt into a lump (for the wisp too), fly over it, clap round it,
## bring what's left of it to a ball, and pop back out of that (he can move at
## once).
@export var melt_time := 0.24
@export var fly_time := 0.24
@export var wrap_time := 0.2
@export var ball_time := 0.06
@export var pop_time := 0.3
## The bites: seconds into the crushing of each, and how much of the item is
## left after it (0..1 of its size); then the ball it all ends as, and how high
## its middle is (metres).
@export var bites: Array[Vector2] = [Vector2(0.1, 0.86), Vector2(0.28, 0.68), Vector2(0.42, 0.54), Vector2(0.54, 0.36)]
@export var crush_time := 0.66
@export var ball_size := 0.13
@export var ball_high := 0.2
## How much a bite squeezes it one way (it bulges the others) and buckles it,
## how far it throws the lump over (radians), and how fast all that dies away
## (per second).
@export var bite_squeeze := 0.5
@export var bite_lumps := 0.4
@export var bite_rock := 0.32
@export var bite_calm := 7.0
## Popping back: how far he springs out of shape, how fast he wobbles (Hz) and
## settles (per second), and when he has (seconds).
@export var pop := 0.42
@export var pop_hz := 3.4
@export var pop_calm := 6.5
@export var pop_over := 0.75

## The wisp: how far it takes him (metres), and how far at most if there's
## nowhere to land by then; how fast (m/s); seconds for the lump to
## curl up into it; how he hops into it on the move (m/s);
## how high its arc is at least and at most (higher only to clear what's in
## the way); how jagged it is (it's the ball_size of the
## blanket's ball); how much it warbles, squashing one way then another, and
## how often a second; and its smoke: metres between puffs, how big they are,
## and how far out from the ball they hang.
@export var wisp_reach := 6.0
@export var wisp_furthest := 10.0
@export var wisp_speed := 14.0
@export var curl_time := 0.1
@export var hop := 1.5
@export var arc_least := 0.55
@export var arc_most := 1.6
@export var wisp_jags := 0.22
@export var warble := 0.16
@export var warble_hz := 7.0
@export var trail_gap := 0.085
@export var trail_size := 0.55
@export var trail_spread := 0.28
## The lump: half its size (metres), what's left of that inside him once he's
## whole, and how much it wobbles out of shape.
@export var lump := Vector3(0.155, 0.2, 0.145)
@export var lump_left := 0.2
@export var lump_lumps := 0.2
## The pool: half its width (metres), seconds for the ball to splash flat,
## till he starts to take shape, and to do it; how far it slides, besides what
## he was going at; at a sprint, how fast he leaps up out of it (m/s); and how
## far he springs out of shape at the end of it (see `pop`).
@export var pool_size := 0.6
@export var splash_time := 0.05
@export var pool_time := 0.1
@export var form_time := 0.42
@export var pool_slide := 0.6
@export var leap_speed := 2.7
@export var form_pop := 0.16
## A door: half as wide as it splats on it (metres), seconds till it starts to
## soak in, and to do it; then, inside, to soak out of the door, to pour down it
## to where he stops, and to ooze up into himself; how far through that (0..1) he starts to bud, and the last
## of the pool's drawn up into him; and half the size of the mound he wells up
## as (metres).
@export var splat_size := 0.42
@export var splat_time := 0.14
@export var soak_time := 0.25
@export var seep_time := 0.3
@export var pour_time := 0.5
@export var ooze_time := 1.0
@export var ooze_buds := 0.3
@export var ooze_drained := 0.85
@export var mound := Vector3(0.3, 0.04, 0.3)

enum Phase { NONE, MELT, FLY, WRAP, CRUSH, BALL, CURL, SHOOT, SOAK, POOL, FORM, POPPED }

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
var _to: Variant = null  # where the wisp's bound (null: he's a blanket)
var _way := Vector3.ZERO
var _path: Curve3D
var _pace := 0.0  # how fast he was going, and will be
var _trip := 0.0  # seconds since he set off
var _was_at := Vector3.ZERO
var _down := Vector3.ZERO  # where it splashes, and how far it slides from there
var _slide := 0.0
var _leap := 0.0  # how fast he leaps up out of it (m/s)
var _landed := false
var _door: HouseDoor  # the door he's shot at (null: none)
var _room: Interior  # and the room he's seeping into, once he's through
var _end_high := 0.0  # how high the wisp ends up over his feet (metres)
var _buds: VoidBuds  # his body, as it melts and takes shape
var _lump_half := Vector3.ZERO
var _lump_at := Vector3.ZERO
var _spring := 0.0  # how far out of shape he pops back (`pop`, `form_pop`)
var _here: Variant = null  # where he's carried along to (null: he's his own)
var _layer := 0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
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
	_to = null
	_pace = 0.0
	_leap = 0.0
	_spring = pop
	_motor.frozen = true
	_melt()
	_go(Phase.MELT)
	return true


## Shoot off as a wisp, the way he's steering (or else facing): false if
## there's nowhere to land that way.
func shoot() -> bool:
	if phase != Phase.NONE or _motor.visual == null:
		return false
	var steer := Vector3(_motor.move_direction.x, 0.0, _motor.move_direction.z)
	_way = steer.normalized() if steer.length() > 0.1 else _motor.hands.facing()
	_pace = maxf(Vector3(_motor.velocity.x, 0.0, _motor.velocity.z).dot(_way), 0.0) if steer.length() > 0.1 else 0.0
	_leap = leap_speed * minf(_pace / _motor.sprint_speed, 1.0)
	_room = null
	_door = HouseDoor.in_line(_motor, _way, wisp_reach)
	if _door:
		_leap = 0.0
		_to = _door.global_position
		var to := _door.front() - _motor.global_position
		_way = Vector3(to.x, 0.0, to.z).normalized()
	else:
		_to = WispPath.landing(_motor, _way, wisp_reach + _pace * _airtime(), wisp_furthest, pool_size)
	if _to == null:
		return false
	_yaw = _motor.facing_yaw
	_turn = angle_difference(_yaw, atan2(-_way.x, -_way.z))
	if _pace > 0.5:
		_motor.errand = _to  # carries on in his stride till he's a wisp
		_motor.velocity.y = hop
	else:
		_pace = 0.0
		_leap = 0.0
		_motor.frozen = true
	_spring = form_pop
	_melt()
	_go(Phase.MELT)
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
		_let_go()
		_here = null
		_be_himself()
		_finish()
		return
	t += delta
	match phase:
		Phase.MELT:
			var u := clampf(t / melt_time, 0.0, 1.0)
			if _motor.frozen:
				_motor.facing_yaw = _yaw + _turn * smoothstep(0.0, 1.0, u)
			_buds.whole = 1.0 - u
			if u >= 1.0:
				if _to == null:
					_become_blanket()
				else:
					_become_wisp()
				_go(Phase.FLY if _to == null else Phase.CURL)
		Phase.CURL:
			_travel(delta)
			if t >= curl_time:
				_go(Phase.SHOOT)
		Phase.SHOOT:
			_travel(delta)
			if _gone() >= _path.get_baked_length():
				if _door:
					_splat()
				else:
					_splash()
				_go(Phase.SOAK if _door else Phase.POOL)
		Phase.SOAK:
			_tell(&"wrapped", clampf(1.0 - t / splash_time, 0.0, 1.0))
			_tell(&"reach", splat_size * lerpf(0.4, 1.0, 1.0 - pow(1.0 - minf(t / pool_time, 1.0), 2.0)) * (1.0 - smoothstep(0.0, 1.0, (t - splat_time) / soak_time)))
			if t >= splat_time and _door:
				var transit := InteriorTransit.find_or_make(_door)
				transit.entered.connect(_seep_in, CONNECT_ONE_SHOT)
				transit.enter(_door, _motor, true)
				_door = null
		Phase.POOL:
			if _room:
				_pour(t)
			else:
				_slither(t)
				_tell(&"wrapped", clampf(1.0 - t / splash_time, 0.0, 1.0))
				_tell(&"reach", pool_size * lerpf(0.4, 1.0, 1.0 - pow(1.0 - minf(t / pool_time, 1.0), 2.0)))
			if t >= (pool_time if _room == null else seep_time + pour_time):
				_let_go()
				_here = null
				if _leap > 0.0:  # he flies it himself, running on
					_motor.velocity = _way * _pace + Vector3.UP * _leap
					_motor.frozen = false
				_form()
				_go(Phase.FORM)
		Phase.FORM:
			var u := clampf(t / (pop_time if _to == null else form_time if _room == null else ooze_time), 0.0, 1.0)
			if _room == null:
				_buds.whole = u
				if _to != null:
					_tell(&"wrapped", smoothstep(0.0, 0.45, u))  # the pool drawn up into it
			else:
				_buds.whole = clampf(inverse_lerp(ooze_buds, 1.0, u), 0.0, 1.0)
				_tell(&"wrapped", minf(u / ooze_drained, 1.0))
			_motor.visual.set(&"tuck", _leap / leap_speed)
			_motor.visual.set(&"pull", _spring * u * u)
			if u >= 1.0:
				_be_himself()
				_motor.frozen = false  # straight on with it
				if _to == null and _head:
					_head.burst(_motor.global_position + Vector3.UP * 0.6, 14, 4.2, 0.42)
				_go(Phase.POPPED)
		Phase.FLY:
			_fly(clampf(t / fly_time, 0.0, 1.0))
			if t >= fly_time:
				_shape_item(1.0, 0.0)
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
				_form()
				_go(Phase.FORM)
		Phase.POPPED:
			_motor.visual.set(&"pull", _spring * exp(-pop_calm * t) * cos(TAU * pop_hz * t))
			if _leap > 0.0 and not _landed:
				_landed = _motor.is_on_floor()
				_motor.visual.set(&"tuck", _leap / leap_speed)  # unfurls once he's down
			if t >= pop_over:
				_finish()


## His body starts to go: the lump's in him already, about to swell.
func _melt() -> void:
	if _mesh == null:
		_make_mesh()
	if _buds == null:
		_buds = VoidBuds.new()
		_motor.visual.get_skeleton().add_child(_buds)
		_buds.setup(_motor, _head)
		_motor.visual.get_skeleton().skeleton_updated.connect(_place_lump)
	_tell(&"ground", -1e3)
	_tell(&"wall", Vector3.ZERO)
	_tell(&"flap", 1.0)
	_tell(&"trail", 0.5)
	_tell(&"wrapped", 1.0)
	_tell(&"rock", Vector2.ZERO)
	_tell(&"rounded", 1.0)
	_tell(&"pooled", 0.0)
	_tell(&"spikes", 0.0)
	_mesh.visible = true
	_buds.take(true)


## Up out of the pool or the ball: himself again, but for his size.
func _form() -> void:
	_motor.visual.visible = true
	if _head and _head.hair:
		_head.hair.visible = true
	_buds.take(true)
	_buds.whole = 0.0
	_tell(&"spikes", 0.0)
	_tell(&"rock", Vector2.ZERO)


## The lump goes round his trunk as he's drawn, a little toward the camera so
## nothing shows through it but what's grown past its edge.
func _place_lump() -> void:
	if phase != Phase.MELT and phase != Phase.FORM:
		return
	var himself := smoothstep(0.2, 0.65, _buds.whole)
	var drawn := _motor.get_global_transform_interpolated().origin
	_lump_at = drawn + _buds.middle - _motor.global_position
	_lump_half = lump * lerpf(1.0, lump_left, himself)
	var sat := 1.0  # on the ground, not in it
	if phase == Phase.FORM and _room:  # up out of the pool, from flat in it
		sat = smoothstep(0.0, ooze_buds * 1.5, t / ooze_time)
		_lump_half = mound.lerp(_lump_half, sat)
	_lump_at.y = maxf(lerpf(drawn.y, _lump_at.y, sat), drawn.y + _lump_half.y * sat)
	if phase == Phase.FORM and _to == null:  # swelling out of the ball
		var swollen := smoothstep(0.0, 0.35, _buds.whole)
		_lump_at = _ball_at().lerp(_lump_at, swollen)
		_lump_half = (Vector3.ONE * ball_size).lerp(_lump_half, swollen)
	_tell(&"item_at", _lump_at)
	_tell(&"item_half", _lump_half)
	_tell(&"lumps", lump_lumps)
	_tell(&"seed", t * 2.5)
	_tell(&"forward", 0.3 * (1.0 - himself))
	if phase == Phase.FORM and _to != null:
		if _room == null:
			_tell(&"over", Vector3(drawn.x, _down.y + 0.1, drawn.z))


## Off as a wisp from where he is now.
func _become_wisp() -> void:
	_from = _motor.global_position
	# All of it on ground level with where he ends up: a shorter slide if
	# there isn't room, then a smaller leap.
	_landed = false
	_end_high = ball_size
	if _door:
		var end := _door.front() + _door.out() * ball_size
		_end_high = end.y - _door.global_position.y
		_path = WispPath.lob(_lump_at, end, minf(arc_least, 0.2 * _lump_at.distance_to(end)))
	else:
		_slide = pool_slide + _pace * pool_time
		var room := WispPath.level_back(_motor, _to, _way, _pace * _airtime() + _slide + pool_size) - pool_size
		if _leap > 0.0:
			_leap = minf(_leap, room / _pace * _gravity * 0.5)
		_slide = clampf(room - _pace * _airtime(), 0.0, _slide)
		_down = _to - _way * (_pace * _airtime() + _slide)
		_path = WispPath.arc(_motor, _lump_at, _down + Vector3.UP * ball_size, arc_least, arc_most, ball_size)
	_trip = 0.0
	_was_at = _path.sample_baked(0.0)
	if _head:
		_head.burst(_was_at, 8, 3.6, trail_size)
	_motor.errand = null
	_motor.frozen = true
	_motor.velocity = Vector3.ZERO
	_motor.set_physics_process(false)  # he's wherever the wisp is
	_layer = _motor.collision_layer
	_motor.collision_layer = 0
	_leave_himself()
	_travel(0.0)


## The wisp on along its arc, its smoke left behind it.
func _travel(delta: float) -> void:
	_trip += delta
	var share := minf(_gone() / _path.get_baked_length(), 1.0)
	var at := _path.sample_baked(share * _path.get_baked_length())
	_here = at - (_lump_at - _from).lerp(Vector3.UP * _end_high, share)
	_tell(&"item_at", at)
	_tell(&"seed", (melt_time + _trip) * 2.5)
	var curled := minf(_trip / curl_time, 1.0)
	_tell(&"lumps", lerpf(lump_lumps, wisp_jags, curled))
	_tell(&"spikes", curled)
	_tell(&"forward", 0.3 * (1.0 - curled))
	var beat := TAU * warble_hz * _trip
	_tell(&"item_half", _lump_half.lerp(ball_size * (Vector3.ONE + warble * Vector3(sin(beat), sin(beat + TAU / 3.0), sin(beat - TAU / 3.0))), curled))
	if _head and delta > 0.0:
		_head.trail(_was_at, at, trail_gap, trail_size, trail_spread)
	_was_at = at


## How far (metres) it's gone: from his own pace up to full speed as it curls
## up, and no slower till it lands.
func _gone() -> float:
	var up := minf(_trip, curl_time)
	return _pace * up + (wisp_speed - _pace) * up * up / (2.0 * curl_time) + wisp_speed * (_trip - up)


## Down: the ball bursts flat into a pool of the blanket.
func _splash() -> void:
	_tell(&"ground", _down.y)
	_tell(&"pooled", 1.0)
	_tell(&"lumps", 0.0)
	_tell(&"forward", 0.08)
	_tell(&"reared", 0.0)
	_tell(&"way", Vector2(_way.x, _way.z))
	_slither(0.0)
	if _head:
		_head.burst(_down + Vector3.UP * 0.1, 10, 4.2, trail_size, _way * 0.6)


## The ball bursts flat on the door.
func _splat() -> void:
	var at := _door.front()
	_tell(&"ground", _door.global_position.y)
	_tell(&"wall", _door.out())
	_tell(&"over", at + Vector3.DOWN * _end_high)
	_tell(&"poured", -_end_high)
	_tell(&"item_at", at + _door.out() * ball_size)
	_tell(&"pooled", 1.0)
	_tell(&"lumps", 0.0)
	_tell(&"forward", 0.08)
	_tell(&"reared", 0.0)
	_tell(&"smear", 0.0)
	if _head:
		_head.burst(at + _door.out() * 0.1, 12, 4.2, trail_size, _door.out() * 0.6)


## He's through, still a pool, on the inside of the door of `room`: down it and
## over to where anyone else would come in.
func _seep_in(room: Interior) -> void:
	if phase != Phase.SOAK:  # knocked out of it on the way
		_motor.frozen = false
		return
	_room = room
	_pace = 0.0
	_down = room.threshold_transform().origin
	_to = room.entry_transform().origin
	_way = _down.direction_to(_to)
	_slide = _down.distance_to(_to)
	_tell(&"ground", _down.y)
	_tell(&"wall", _way)
	_tell(&"over", _down)
	_tell(&"flap", 0.2)
	_tell(&"trail", 2.0)
	_tell(&"way", Vector2(0.0, 1.0))  # (down the door)
	_tell(&"wrapped", 0.0)
	_pour(0.0)
	_go(Phase.POOL)


## Seconds in the air, leaping out of the pool.
func _airtime() -> float:
	return 2.0 * _leap / _gravity


## The pool, and him in it, slid on `time` seconds from where it splashed: fast
## at first, then at his own pace.
func _slither(time: float) -> void:
	var gone := func(x: float) -> float: return _pace * x + pool_slide * (1.0 - exp(-x / 0.07))
	_here = _down + _way * _slide * gone.call(time) / gone.call(pool_time)
	_tell(&"over", _here + Vector3.UP * 0.1)
	_tell(&"item_at", _here + Vector3.UP * ball_size)
	_tell(&"smear", 0.8 * exp(-time / 0.08))


## The pool `time` seconds after he's through the door: soaking out of it as big
## as it went in, then down it, drawn out as it goes, and spreading on the floor.
func _pour(time: float) -> void:
	var u := clampf((time - seep_time) / pour_time, 0.0, 1.0)
	var poured := lerpf(-_end_high, _slide, smoothstep(0.0, 1.0, u))
	_here = _down + _way * maxf(poured, 0.0)
	_tell(&"poured", poured)
	_tell(&"item_at", _here)
	_tell(&"reach", lerpf(splat_size * smoothstep(0.0, seep_time, time), pool_size, u * u))
	_tell(&"smear", 0.6 * sin(PI * u))


## The camera follows him, so he's carried along with it.
func _physics_process(_delta: float) -> void:
	if _here is Vector3:
		_motor.global_position = _here


## A body in the world again, wherever he's got to.
func _let_go() -> void:
	_motor.errand = null
	if _here == null or _motor.collision_layer != 0:
		return
	_motor.collision_layer = _layer
	if not _motor.ragdoll.limp:
		_motor.set_physics_process(true)


## Up and over the item, the lump flung open, its far edge reared up like a
## wave.
func _fly(u: float) -> void:
	var out := 1.0 - (1.0 - u) * (1.0 - u)
	var top := Vector3(_middle().x, _box.end.y + 0.42, _middle().z)
	var at := _lump_at.lerp(top, out) + Vector3.UP * 0.35 * sin(PI * u)
	_tell(&"over", at)
	_tell(&"item_at", at)
	_tell(&"wrapped", 1.0 - smoothstep(0.0, 0.75, out))
	_tell(&"lumps", lump_lumps * (1.0 - out))
	_tell(&"forward", 0.3 * (1.0 - out))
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
	middle.y = lerpf(_box.position.y + half.y, _ball_at().y, u)
	_tell(&"item_at", middle)


## The ball it all ends as.
func _ball_at() -> Vector3:
	return Vector3(_middle().x, _box.position.y + ball_high, _middle().z)


func _become_blanket() -> void:
	_leave_himself()
	var to := _middle() - _from
	_tell(&"way", Vector2(to.x, to.z).normalized())
	_tell(&"reach", maxf(_box.size.x, _box.size.z) * 0.5 + _box.size.y * 0.75)
	_tell(&"ground", _box.position.y)
	_tell(&"smear", 0.0)
	_squeeze = Vector3.ONE
	_fly(0.0)


## Nothing of his own shape left, but a puff of smoke.
func _leave_himself() -> void:
	_buds.take(false)
	_motor.visual.visible = false
	if _head:
		if _head.hair:
			_head.hair.visible = false
		_head.burst(_lump_at, 10, 2.6, 0.5)


func _be_himself() -> void:
	if _mesh:
		_mesh.visible = false
	if _buds:
		_buds.take(false)
	_motor.visual.visible = true
	if _head and _head.hair:
		_head.hair.visible = true


func _finish() -> void:
	_motor.visual.set(&"pull", 0.0)
	_door = null
	_room = null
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
