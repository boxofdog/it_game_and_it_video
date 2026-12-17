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

@export_group("Idle Drift")
## When the player stands still a while, the view wanders slowly and slightly,
## like a hand-held camera at rest; it settles back as soon as they move.
## It slides only (no turning), so the pixels glide instead of shimmering.
@export var idle_drift: bool = true
## Seconds standing still before it starts, and how long it takes to ease in
## and to settle back.
@export var drift_delay: float = 4.0
@export var drift_ease_in: float = 4.0
@export var drift_settle: float = 0.6
## How far it wanders across and up/down the screen, in metres, and roughly
## how long one slow sweep takes, in seconds.
@export var drift_amount: Vector2 = Vector2(0.3, 0.18)
@export var drift_period: float = 24.0

@export_group("Outline")
## Outline the world over the finished picture (see screen_outline.gdshader).
## Characters keep their own outline.
@export var screen_outline: bool = true

## Sub-pixel remainder from snapping, in low-res pixels. Read by PixelDisplay.
var snap_offset: Vector2 = Vector2.ZERO

## The idle drift's current offset from the follow point (world metres).
var drift_offset: Vector3 = Vector3.ZERO

var _focus: Vector3
var _still_time := 0.0
var _drift_weight := 0.0
var _drift_time := 0.0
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
		_update_drift(delta)
	size = zoom
	_update_transform()


## Eases the idle drift in once the target has stood still for drift_delay,
## and back out quickly when it moves. Two slow, unrelated sweeps across and
## one up/down, so it never visibly repeats.
func _update_drift(delta: float) -> void:
	var body := target as CharacterBody3D
	var moving := body != null and Vector2(body.velocity.x, body.velocity.z).length() > 0.05
	_still_time = 0.0 if moving else _still_time + delta
	var want := 1.0 if idle_drift and _still_time >= drift_delay else 0.0
	var rate := 1.0 / maxf(drift_ease_in if want > _drift_weight else drift_settle, 0.01)
	_drift_weight = move_toward(_drift_weight, want, rate * delta)
	if _drift_weight <= 0.0:
		drift_offset = Vector3.ZERO
		return
	_drift_time += delta
	var w := TAU / maxf(drift_period, 1.0)
	var across := sin(_drift_time * w) * 0.75 + sin(_drift_time * w * 2.71 + 0.8) * 0.25
	var up := sin(_drift_time * w * 1.37 + 1.9)
	var b := Basis.from_euler(Vector3(deg_to_rad(pitch_degrees), _yaw, 0.0))
	drift_offset = (b.x * across * drift_amount.x + b.y * up * drift_amount.y) * smoothstep(0.0, 1.0, _drift_weight)


func _update_transform() -> void:
	var b := Basis.from_euler(Vector3(deg_to_rad(pitch_degrees), _yaw, 0.0))
	var cam_pos := _focus + drift_offset + b.z * distance
	snap_offset = Vector2.ZERO

	if pixel_snap:
		# Size of one low-res pixel, in world metres
		var texel := size / float(get_viewport().get_visible_rect().size.y)
		# Use the same interpolated anchor as the follow calculation. Snapping
		# in world space instead shifts the target's sampling grid every frame.
		var lag := _focus + drift_offset - _target_position() if target else _focus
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
## physics interpolation smooths the drawn position between them. While a
## character lies limp the camera follows its body (the hips), not the spot it
## was knocked from, so it doesn't tumble off screen; getting up puts the
## character back where the hips are, so the camera carries straight on.
func _target_position() -> Vector3:
	var motor := target as CharacterMotor
	if motor and motor.ragdoll and motor.ragdoll.limp:
		var hips := motor.ragdoll.hips_position()
		return Vector3(hips.x, motor.global_position.y, hips.z)
	return target.get_global_transform_interpolated().origin


## Jump straight to the target with no smoothing (e.g. after respawning).
func snap_to_target() -> void:
	if target:
		_focus = target.global_position
	_still_time = 0.0
	_drift_weight = 0.0
	drift_offset = Vector3.ZERO
	_update_transform()
