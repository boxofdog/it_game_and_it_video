extends Node
## Steers the parent CharacterMotor from player input. Movement is relative to
## the camera, so "up" always means up the screen. Input bindings live in
## project.godot. Also handles what happens when the player drowns.

## PLACEHOLDER TEXT: shown on the death screen. Replace with the real reason!
const DROWN_MESSAGE := "You went too deep..."

@onready var motor: CharacterMotor = get_parent()

var _spawn_point: Vector3


func _ready() -> void:
	motor.add_to_group("player")
	_spawn_point = motor.global_position
	motor.drowned.connect(_on_drowned)


func _physics_process(_delta: float) -> void:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var cam := motor.get_viewport().get_camera_3d()
	var cam_yaw := cam.global_rotation.y if cam else 0.0
	motor.move_direction = Basis(Vector3.UP, cam_yaw) * Vector3(input.x, 0, input.y)
	motor.sprinting = Input.is_action_pressed("sprint")


func _on_drowned() -> void:
	var v := motor.visual
	var sink := create_tween()
	if v:
		sink.tween_property(v, "position:y", -1.3, 1.2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	var screen := get_tree().get_first_node_in_group("death_screen")
	if screen:
		await screen.fade_out(DROWN_MESSAGE)
	else:
		await sink.finished
	motor.teleport(_spawn_point)
	if motor.visual:
		motor.visual.position.y = 0.0
	var cam := motor.get_viewport().get_camera_3d()
	if cam and cam.has_method("snap_to_target"):
		cam.snap_to_target()
	if screen:
		await screen.fade_in()
	motor.frozen = false
