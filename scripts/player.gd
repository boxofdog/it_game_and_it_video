extends CharacterBody3D
## Placeholder player character.
##
## Walk with WASD / arrow keys / left stick, Space / A-button to jump, Shift to
## sprint. Movement is relative to the camera, so "up" on the stick always
## means "up the screen", whichever way the camera is rotated.
## The numbers below show up in the Inspector so you can tweak the "feel"
## without touching code.

@export_group("Movement")
@export var walk_speed: float = 4.0
@export var sprint_speed: float = 7.0
@export var acceleration: float = 14.0
@export var air_control: float = 0.4
@export var jump_velocity: float = 5.0
@export var turn_speed: float = 14.0

@onready var model: Node3D = $Model

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _physics_process(delta: float) -> void:
	# Gravity and jumping
	if not is_on_floor():
		velocity.y -= _gravity * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = jump_velocity

	# Movement is relative to the way the camera is facing
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var cam := get_viewport().get_camera_3d()
	var cam_yaw := cam.global_rotation.y if cam else 0.0
	var direction := Basis(Vector3.UP, cam_yaw) * Vector3(input.x, 0, input.y)

	var speed := sprint_speed if Input.is_action_pressed("sprint") else walk_speed
	var target := direction * speed
	var weight := clampf((acceleration if is_on_floor() else acceleration * air_control) * delta, 0.0, 1.0)
	velocity.x = lerpf(velocity.x, target.x, weight)
	velocity.z = lerpf(velocity.z, target.z, weight)

	# Turn the model to face the way it's moving
	if direction.length() > 0.1:
		var target_yaw := atan2(-direction.x, -direction.z)
		model.rotation.y = lerp_angle(model.rotation.y, target_yaw, clampf(turn_speed * delta, 0.0, 1.0))

	move_and_slide()
