class_name IsoCamera
extends Camera3D
## Isometric-style follow camera for the pixel-art look.
##
## Uses an orthographic (no perspective) projection at a fixed angle, follows a
## target smoothly, and can be rotated in steps with Q / E (or the shoulder buttons).
##
## Pixel snapping: the camera only ever moves in whole-pixel steps of the
## low-res render, which stops the "shimmering" you'd otherwise get on edges
## when the camera moves. The leftover sub-pixel amount is exposed as
## `snap_offset`, and the PixelDisplay slides the final image by that much
## so camera motion still looks perfectly smooth.

@export var target: Node3D
@export var follow_speed: float = 6.0

@export_group("Angle")
## Classic isometric is about -35.26 degrees. Steeper (more negative) looks more top-down.
@export var pitch_degrees: float = -35.264
@export var yaw_degrees: float = 45.0
@export var rotate_step_degrees: float = 45.0
@export var rotate_speed: float = 10.0

@export_group("Framing")
## How many metres of world fit vertically on screen. Smaller = more zoomed in.
@export var zoom: float = 18.0
@export var distance: float = 40.0
@export var pixel_snap: bool = true

## Sub-pixel remainder from snapping, in low-res pixels. Read by PixelDisplay.
var snap_offset: Vector2 = Vector2.ZERO

var _focus: Vector3
var _yaw: float
var _yaw_goal: float


func _ready() -> void:
	projection = PROJECTION_ORTHOGONAL
	size = zoom
	_yaw = deg_to_rad(yaw_degrees)
	_yaw_goal = _yaw
	if target:
		_focus = target.global_position
	_update_transform()


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("camera_rotate_left"):
		_yaw_goal -= deg_to_rad(rotate_step_degrees)
	if Input.is_action_just_pressed("camera_rotate_right"):
		_yaw_goal += deg_to_rad(rotate_step_degrees)
	_yaw = lerp_angle(_yaw, _yaw_goal, 1.0 - exp(-rotate_speed * delta))

	if target:
		_focus = _focus.lerp(target.global_position, 1.0 - exp(-follow_speed * delta))
	size = zoom
	_update_transform()


func _update_transform() -> void:
	var b := Basis.from_euler(Vector3(deg_to_rad(pitch_degrees), _yaw, 0.0))
	var cam_pos := _focus + b.z * distance
	snap_offset = Vector2.ZERO

	if pixel_snap:
		# Size of one low-res pixel, in world metres
		var texel := size / float(get_viewport().get_visible_rect().size.y)
		# Work in the camera's own right/up/back frame, snap right & up to the pixel grid
		var local := b.inverse() * cam_pos
		var snapped_local := Vector3(snappedf(local.x, texel), snappedf(local.y, texel), local.z)
		snap_offset = Vector2(local.x - snapped_local.x, local.y - snapped_local.y) / texel
		cam_pos = b * snapped_local

	global_transform = Transform3D(b, cam_pos)
