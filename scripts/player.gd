extends CharacterBody3D
## Placeholder player character.
##
## Walk with WASD / arrow keys / left stick, Shift to sprint. No jumping, by
## design: like Animal Crossing, ramps are the only way between levels.
## Movement is relative to the camera, so "up" on the stick always means "up
## the screen", whichever way the camera is rotated.
##
## Wading into the lake slows you down; go deeper than the WorldGrid's
## `deadly_depth` and you drown and respawn where you started.
## The numbers below show up in the Inspector so you can tweak the "feel"
## without touching code.

signal drowned

## PLACEHOLDER TEXT: shown on the death screen. Replace with the real reason!
const DROWN_MESSAGE := "You went too deep..."

@export_group("Movement")
@export var walk_speed: float = 4.0
@export var sprint_speed: float = 7.0
@export var acceleration: float = 14.0
@export var air_control: float = 0.4
@export var turn_speed: float = 14.0
## How slow you get just before the water becomes deadly (0.5 = half speed).
@export_range(0.1, 1.0, 0.05) var deep_water_speed: float = 0.45

@onready var model: Node3D = $Model

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _spawn_point: Vector3
var _dying := false
var _grid: WorldGrid


func _ready() -> void:
	_spawn_point = global_position
	add_to_group("player")


func _physics_process(delta: float) -> void:
	if _dying:
		return
	if _grid == null:
		_grid = get_tree().get_first_node_in_group("world_grid") as WorldGrid

	# Gravity (keeps us glued to slopes and ramps)
	if not is_on_floor():
		velocity.y -= _gravity * delta

	# How deep in the lake are we?
	var water_depth := 0.0
	var deadly := INF
	if _grid:
		water_depth = _grid.get_water_depth_at(global_position)
		deadly = _grid.deadly_depth
	if water_depth > deadly:
		_drown()
		return

	# Movement is relative to the way the camera is facing
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var cam := get_viewport().get_camera_3d()
	var cam_yaw := cam.global_rotation.y if cam else 0.0
	var direction := Basis(Vector3.UP, cam_yaw) * Vector3(input.x, 0, input.y)

	var speed := sprint_speed if Input.is_action_pressed("sprint") else walk_speed
	speed *= lerpf(1.0, deep_water_speed, clampf(water_depth / deadly, 0.0, 1.0))
	var target := direction * speed
	var weight := clampf((acceleration if is_on_floor() else acceleration * air_control) * delta, 0.0, 1.0)
	velocity.x = lerpf(velocity.x, target.x, weight)
	velocity.z = lerpf(velocity.z, target.z, weight)

	# Turn the model to face the way it's moving
	if direction.length() > 0.1:
		var target_yaw := atan2(-direction.x, -direction.z)
		model.rotation.y = lerp_angle(model.rotation.y, target_yaw, clampf(turn_speed * delta, 0.0, 1.0))

	move_and_slide()


func _drown() -> void:
	_dying = true
	velocity = Vector3.ZERO
	drowned.emit()
	# Sink beneath the surface...
	var sink := create_tween()
	sink.tween_property(model, "position:y", -1.3, 1.2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	var screen := get_tree().get_first_node_in_group("death_screen")
	if screen:
		await screen.fade_out(DROWN_MESSAGE)
	else:
		await sink.finished
	# ...and wake up back at the start
	global_position = _spawn_point
	model.position.y = 0.0
	var cam := get_viewport().get_camera_3d()
	if cam and cam.has_method("snap_to_target"):
		cam.snap_to_target()
	if screen:
		await screen.fade_in()
	_dying = false
