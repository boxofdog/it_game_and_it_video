extends Node
## Steers the parent CharacterMotor from player input. Movement is relative to
## the camera, so "up" always means up the screen. Input bindings live in
## project.godot. He looks where you point, independent of where he goes:
## at whatever is under the mouse, or along the right stick (whichever was
## used last). Also handles what happens when the player drowns.

## PLACEHOLDER TEXT: shown on the death screen. Replace with the real reason!
const DROWN_MESSAGE := "You went too deep..."

## Look at the point under the mouse cursor.
@export var mouse_look := true
## How far out (m) the right stick points his gaze.
@export var stick_look_distance := 4.0
## He looks this high (m) above the ground under the cursor, so a cursor
## close by doesn't have him staring at his toes.
@export var look_height := 0.5
## With the cursor this close to him (m, along the ground) he just looks ahead.
@export var look_dead_zone := 0.7

@onready var motor: CharacterMotor = get_parent()

var _spawn_point: Vector3
var _stick_last := false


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
	_update_look(cam, cam_yaw)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_stick_last = false


func _update_look(cam: Camera3D, cam_yaw: float) -> void:
	var v := motor.visual
	if v == null:
		return
	var stick := Input.get_vector("look_left", "look_right", "look_forward", "look_back")
	if stick.length() > 0.3:
		_stick_last = true
		var out := Basis(Vector3.UP, cam_yaw) * Vector3(stick.x, 0, stick.y).normalized()
		v.look_at_point(motor.global_position + out * stick_look_distance + Vector3.UP * look_height)
		return
	var target = null if motor.frozen or _stick_last or not mouse_look or cam == null else _point_under_mouse(cam)
	if target == null or Vector2(target.x - motor.global_position.x, target.z - motor.global_position.z).length() < look_dead_zone:
		v.set_head_look()
	else:
		v.look_at_point(target + Vector3.UP * look_height)


## The point in the world under the cursor (what it's over, else the ground
## at his feet' height), or null with the cursor off the game view.
func _point_under_mouse(cam: Camera3D):
	var vp := motor.get_viewport()
	var at := vp.get_mouse_position()
	if not vp.get_visible_rect().has_point(at) or not get_window().has_focus():
		return null
	var from := cam.project_ray_origin(at)
	var dir := cam.project_ray_normal(at)
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * 200.0)
	query.exclude = [motor.get_rid()]
	var hit := motor.get_world_3d().direct_space_state.intersect_ray(query)
	if hit:
		return hit.position
	return Plane(Vector3.UP, motor.global_position.y).intersects_ray(from, dir)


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
