class_name CharacterMotor
extends CharacterBody3D
## Shared body for the player and NPCs: physics, collision, wading and facing.
##
## A controller (player input, NPC AI) steers it by setting `move_direction`
## and `sprinting`. It knows nothing about how the character looks: the
## appearance is a swappable CharacterVisual in the "Visual" slot, driven only
## through that interface. Swap looks with set_visual() or `visual_scene`.

signal drowned
signal visual_changed(visual: CharacterVisual)

@export_group("Movement")
@export var walk_speed: float = 2.0
@export var sprint_speed: float = 4.0
@export var acceleration: float = 14.0
@export var air_control: float = 0.4
@export var turn_speed: float = 14.0
## How quickly a sprint builds up past walking pace (m/s per second).
@export var sprint_ramp: float = 4.0
## Letting go after sprinting flat out this long (seconds) is a hard stop.
@export var hard_stop_after: float = 0.6
## Reversing faster than this (m/s) skids to a halt before turning around.
@export var skid_speed: float = 3.0
## How hard a skid brakes (like acceleration; lower slides further).
@export var skid_friction: float = 10.0
## How long (seconds) turning round on one peg takes after a skid.
@export var pivot_time: float = 0.3
## Slopes: speed changes by this fraction per unit of incline (rise over run),
## slower uphill and faster down. A starter ramp is about 0.6.
@export var slope_speed: float = 0.25
## Stairs are clambered up on all fours: this much of the usual pace.
@export var stairs_climb_speed: float = 0.6
## Going downhill faster than this (m/s) for `trip_after` seconds trips him onto
## his bottom: he slides, slowing by `slide_friction` once off the slope, and
## takes `get_up_time` to get back up.
@export var trip_speed: float = 4.2
@export var trip_after: float = 0.12
@export var slide_friction: float = 5.0
@export var get_up_time: float = 0.5
## How slow you get just before the water becomes deadly (0.5 = half speed).
@export_range(0.1, 1.0, 0.05) var deep_water_speed: float = 0.45

@export_group("Appearance")
## Any CharacterVisual scene, or an imported .glb (wrapped automatically).
@export var visual_scene: PackedScene:
	set(value):
		visual_scene = value
		if is_node_ready():
			set_visual(value)

## Set by the controller each frame: desired world-space direction (length 0..1).
var move_direction := Vector3.ZERO
var sprinting := false
## While frozen the body ignores steering (cutscenes, dialogue, dying...).
var frozen := false
## Which way the character faces, in radians around Y (0 = facing -Z).
var facing_yaw := 0.0
## True while skidding to a halt before a turnaround (facing is held).
var skidding := false
## True while pivoting round on the spot after a skid (then he scrambles off).
var pivoting := false
var visual: CharacterVisual

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _grid: WorldGrid
var _was_steering := false
## Rise over run of the ground in the direction of travel (+ uphill).
var incline := 0.0
var _full_sprint_time := 0.0
var _pivot_left := 0.0
## Tripped going downhill: sliding on his bottom (or getting up after it).
var sliding := false
var _too_fast := 0.0
var _get_up_left := 0.0
var _pivot_sign := 1.0

@onready var _visual_slot: Node3D = $Visual


func _ready() -> void:
	if visual_scene:
		set_visual(visual_scene)
	else:
		for child in _visual_slot.get_children():
			if child is CharacterVisual:
				_attach_visual(child)


## Replace the character's appearance. Gameplay state (position, velocity,
## facing) is untouched.
func set_visual(scene: PackedScene) -> CharacterVisual:
	for child in _visual_slot.get_children():
		child.queue_free()
		_visual_slot.remove_child(child)
	if scene == null:
		visual = null
		return null
	var inst := scene.instantiate()
	if not inst is CharacterVisual:
		inst = GlbCharacterVisual.wrap(inst)
	_visual_slot.add_child(inst)
	_attach_visual(inst)
	return visual


func _attach_visual(v: CharacterVisual) -> void:
	visual = v
	visual.set_facing(facing_yaw)
	visual_changed.emit(visual)


## A named attachment point (see CharacterVisual.ATTACH_*), or null.
func get_attachment(point: StringName) -> Node3D:
	return visual.get_attachment(point) if visual else null


func teleport(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	reset_physics_interpolation()  # jump there, don't glide


func _motion_event(event: StringName) -> void:
	if visual:
		visual.motion_event(event)


## Water depth at the character's feet (0 when dry).
func get_water_depth() -> float:
	return _grid.get_water_depth_at(global_position) if _grid else 0.0


func _physics_process(delta: float) -> void:
	if _grid == null:
		_grid = get_tree().get_first_node_in_group("world_grid") as WorldGrid

	if not is_on_floor():
		velocity.y -= _gravity * delta

	var water_depth := get_water_depth()
	var deadly := _grid.deadly_depth if _grid else INF
	if water_depth > deadly and not frozen:
		frozen = true
		velocity = Vector3.ZERO
		drowned.emit()

	var direction := Vector3.ZERO if frozen else Vector3(move_direction.x, 0, move_direction.z).limit_length(1.0)
	var speed := sprint_speed if sprinting else walk_speed
	speed *= lerpf(1.0, deep_water_speed, clampf(water_depth / deadly, 0.0, 1.0))
	var steering := direction.length() > 0.1
	# Climbing is a little slower and going downhill a little faster.
	if is_on_floor():
		var n := get_floor_normal()
		var d := direction.normalized() if steering else Vector3.ZERO
		incline = -(n.x * d.x + n.z * d.z) / maxf(n.y, 0.1)
	speed *= clampf(1.0 - slope_speed * incline, 0.6, 1.4)
	var on_stairs := _grid != null and _grid.get_kind(_grid.world_to_cell(global_position)) == WorldGrid.Kind.STAIRS
	if on_stairs and incline > 0.2:
		speed *= stairs_climb_speed
	var target := direction * speed
	var ground := Vector2(velocity.x, velocity.z)
	if _update_slide(ground, delta):
		_finish_move(on_stairs, delta)
		return
	# Moments the visual can react to: setting off, letting go, skidding into
	# a turnaround, pivoting round on one peg and scrambling off.
	if steering and not _was_steering:
		_motion_event(&"start_sprint" if sprinting else &"start")
	elif _was_steering and not steering:
		_motion_event(&"hard_stop" if _full_sprint_time >= hard_stop_after else &"stop")
	_was_steering = steering
	if not skidding and steering and ground.length() > skid_speed \
			and Vector2(direction.x, direction.z).normalized().dot(ground.normalized()) < -0.5:
		skidding = true
		_motion_event(&"skid")
	elif skidding and (not steering or ground.length() < 0.6):
		skidding = false
		if steering:
			# Turn round on the peg on the inside of the turn.
			var turn := angle_difference(facing_yaw, atan2(-direction.x, -direction.z))
			_pivot_sign = 1.0 if turn >= 0.0 else -1.0
			pivoting = true
			_pivot_left = pivot_time
			_motion_event(&"pivot_left" if _pivot_sign > 0.0 else &"pivot_right")
	if pivoting:
		_pivot_left -= delta
		if steering:
			var want := atan2(-direction.x, -direction.z)
			var turn := angle_difference(facing_yaw, want)
			var step := PI / pivot_time * delta
			if absf(turn) > PI * 0.85:
				facing_yaw += _pivot_sign * step  # keep going the way the pivot started
			else:
				facing_yaw = rotate_toward(facing_yaw, want, step)
		if not steering:
			pivoting = false
		elif _pivot_left <= 0.0:
			pivoting = false
			_motion_event(&"scramble")
	var rate := skid_friction if skidding else acceleration
	if skidding or pivoting:
		target = Vector3.ZERO  # brake to a halt and turn round before setting off
	var weight := clampf((rate if is_on_floor() else rate * air_control) * delta, 0.0, 1.0)
	var was_speed := ground.length()
	velocity.x = lerpf(velocity.x, target.x, weight)
	velocity.z = lerpf(velocity.z, target.z, weight)
	# Past walking pace a sprint builds up gradually instead of snapping to speed.
	var now := Vector2(velocity.x, velocity.z)
	var cap := maxf(walk_speed, was_speed + sprint_ramp * delta)
	if now.length() > cap:
		now = now.limit_length(cap)
		velocity.x = now.x
		velocity.z = now.y
	if sprinting and steering and now.length() > sprint_speed * 0.9:
		_full_sprint_time += delta
	else:
		_full_sprint_time = 0.0

	if steering and not skidding and not pivoting:
		facing_yaw = lerp_angle(facing_yaw, atan2(-direction.x, -direction.z), clampf(turn_speed * delta, 0.0, 1.0))

	_finish_move(on_stairs, delta)


func _finish_move(on_stairs: bool, delta: float) -> void:
	move_and_slide()
	if visual:
		visual.set_facing(facing_yaw)
		visual.update_ground(incline, on_stairs, _grid.get_step_offset(global_position) if _grid else 0.0, delta)
		visual.update_locomotion(Vector2(velocity.x, velocity.z).length(), walk_speed, sprint_speed, delta)


## Tripping and sliding on his bottom after going downhill too fast. Returns
## true while it has control of the body (steering is ignored).
func _update_slide(ground: Vector2, delta: float) -> bool:
	if not sliding:
		var downhill := is_on_floor() and incline < -0.25 and ground.length() > trip_speed
		_too_fast = _too_fast + delta if downhill else 0.0
		if _too_fast < trip_after or frozen:
			return false
		sliding = true
		skidding = false
		pivoting = false
		_too_fast = 0.0
		_get_up_left = get_up_time
		_motion_event(&"trip")
	var slope := 0.0
	if is_on_floor():
		var n := get_floor_normal()
		slope = Vector2(n.x, n.z).length() / maxf(n.y, 0.1)
	var speed := ground.length()
	if slope > 0.2:
		speed += 2.0 * delta  # still going down: keep sliding
	else:
		speed = maxf(speed - slide_friction * delta, 0.0)
	var dir := ground.normalized() if ground.length() > 0.01 else Vector2.ZERO
	velocity.x = dir.x * speed
	velocity.z = dir.y * speed
	if speed < 0.3:
		if _get_up_left == get_up_time:
			_motion_event(&"get_up")
		_get_up_left -= delta
		if _get_up_left <= 0.0:
			sliding = false
			_was_steering = false  # setting off again counts as a fresh start
			return false
	return true
