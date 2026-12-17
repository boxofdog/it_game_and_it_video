class_name IsoCamera
extends Camera3D
## Isometric-style follow camera for the pixel-art look.
##
## Uses an orthographic (no perspective) projection at a fixed angle, follows a
## target smoothly, and rotates in steps; bindings live in project.godot.
##
## Snap the camera's lag behind the target in low-resolution pixels. This
## keeps the character on a consistent pixel grid while the world scrolls.
## PixelDisplay applies the remaining fraction to the upscaled image.

const SCREEN_OUTLINE := preload("res://shaders/screen_outline.gdshader")

@export var target: Node3D
@export var follow_speed: float = 6.0

@export_group("Angle")
## Classic isometric is about -35.26 degrees. Steeper (more negative) looks more top-down.
@export var pitch_degrees: float = -25.0
@export var yaw_degrees: float = 45.0
@export var rotate_step_degrees: float = 45.0
@export var rotate_speed: float = 10.0

@export_group("Framing")
## How many metres of world fit vertically on screen. Smaller = more zoomed in.
@export var zoom: float = 6.0
@export var distance: float = 40.0
@export var pixel_snap: bool = true

@export_group("Tiny Globe")
## Bend the world like a little planet (purely visual, physics stays flat).
@export var world_curve_enabled: bool = true
## Radius of the globe in metres. Smaller = stronger curve. Try 20 to 80.
@export_range(5.0, 200.0, 1.0) var world_curve_radius: float = 22.0

@export_group("Outline")
## Outline the world over the finished picture (see screen_outline.gdshader).
## Characters keep their own outline.
@export var screen_outline: bool = true

## Sub-pixel remainder from snapping, in low-res pixels. Read by PixelDisplay.
var snap_offset: Vector2 = Vector2.ZERO

var _focus: Vector3
var _yaw: float
var _yaw_goal: float


func _ready() -> void:
	projection = PROJECTION_ORTHOGONAL
	size = zoom
	# Keep the depth range snug around the visible world. A tight range gives
	# the depth buffer more precision, which avoids speckly "z-fighting" on
	# the far, strongly-bent parts of the tiny globe.
	near = maxf(0.05, distance - 25.0)
	far = distance + 50.0
	# The camera moves every rendered frame itself; it follows the player's
	# smoothed (interpolated) position rather than being interpolated.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_yaw = deg_to_rad(yaw_degrees)
	_yaw_goal = _yaw
	if screen_outline:
		_add_screen_outline()
	if target:
		_focus = _target_position()
	_update_transform()


func _process(delta: float) -> void:
	if Input.is_action_just_pressed("camera_rotate_left"):
		_yaw_goal -= deg_to_rad(rotate_step_degrees)
	if Input.is_action_just_pressed("camera_rotate_right"):
		_yaw_goal += deg_to_rad(rotate_step_degrees)
	_yaw = lerp_angle(_yaw, _yaw_goal, 1.0 - exp(-rotate_speed * delta))

	if target:
		_focus = _focus.lerp(_target_position(), 1.0 - exp(-follow_speed * delta))
	size = zoom
	_update_transform()


func _update_transform() -> void:
	var b := Basis.from_euler(Vector3(deg_to_rad(pitch_degrees), _yaw, 0.0))
	var cam_pos := _focus + b.z * distance
	snap_offset = Vector2.ZERO

	if pixel_snap:
		# Size of one low-res pixel, in world metres
		var texel := size / float(get_viewport().get_visible_rect().size.y)
		# Use the same interpolated anchor as the follow calculation. Snapping
		# in world space instead shifts the target's sampling grid every frame.
		var lag := _focus - _target_position() if target else _focus
		var pixels := Vector2(lag.dot(b.x), lag.dot(b.y)) / texel
		snap_offset = pixels - pixels.round()
		cam_pos -= (b.x * snap_offset.x + b.y * snap_offset.y) * texel

	global_transform = Transform3D(b, cam_pos)
	# Keep the bend centred on the rendered view.
	_update_world_curve(b, cam_pos - b.z * distance)


func _update_world_curve(b: Basis, origin: Vector3) -> void:
	var forward := -b.z
	forward.y = 0.0
	RenderingServer.global_shader_parameter_set("curve_origin", origin)
	RenderingServer.global_shader_parameter_set("curve_forward", forward.normalized())
	RenderingServer.global_shader_parameter_set("curve_radius", world_curve_radius if world_curve_enabled else 0.0)
	RenderingServer.global_shader_parameter_set("camera_back", b.z)
	RenderingServer.global_shader_parameter_set("main_camera_position", global_position)
	# Metres per low-res pixel (orthographic), for pixel-wide outlines.
	var view_height := get_viewport().get_visible_rect().size.y
	if view_height > 0.0:
		RenderingServer.global_shader_parameter_set("pixel_world_size", size / view_height)
	if target:
		RenderingServer.global_shader_parameter_set("player_position", _target_position())


## A full-screen quad in front of the camera that draws the world's outline.
func _add_screen_outline() -> void:
	var quad := MeshInstance3D.new()
	quad.name = "ScreenOutline"
	var mesh := QuadMesh.new()
	mesh.size = Vector2(2, 2)
	quad.mesh = mesh
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	quad.extra_cull_margin = 16384.0  # it covers the screen wherever it is
	quad.position = Vector3(0, 0, -distance)
	quad.set_meta("no_curve", true)
	var mat := ShaderMaterial.new()
	mat.shader = SCREEN_OUTLINE
	mat.render_priority = -127  # after the characters' masks (-128), before other see-through things, so they cover it
	var env := get_world_3d().environment if get_world_3d() else null
	if env and env.fog_enabled:
		mat.set_shader_parameter("fog_begin", env.fog_depth_begin)
		mat.set_shader_parameter("fog_end", env.fog_depth_end)
	quad.material_override = mat
	add_child(quad)


## Where the target is drawn this frame: physics moves it in 60 Hz ticks, and
## physics interpolation smooths the drawn position between them.
func _target_position() -> Vector3:
	return target.get_global_transform_interpolated().origin


## Jump straight to the target with no smoothing (e.g. after respawning).
func snap_to_target() -> void:
	if target:
		_focus = target.global_position
	_update_transform()
