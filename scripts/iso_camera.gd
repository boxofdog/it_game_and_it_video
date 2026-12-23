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

@export_group("Overlook")
## The map overlook for placing structures (proposal, awaiting owner review):
## the view flies up off the player to look down over the map from higher up
## and more nearly top-down, `overlook_pitch` degrees, showing
## `overlook_zoom` metres. It pans with the movement controls
## (`overlook_pan` metres a second at the default zoom), tilts while
## camera_tilt_up/down (keys, right stick, middle-mouse drag) are held, up to
## `tilt_range` degrees either way, and springs back to `overlook_pitch` when
## let go. `overlook_speed` is how quickly it flies up and back down.
@export var overlook_pitch: float = -62.0
@export var overlook_zoom: float = 18.0
@export var overlook_pan: float = 12.0
@export var overlook_speed: float = 1.8
@export var tilt_range: float = 22.0
@export var tilt_speed: float = 70.0
@export var tilt_spring: float = 7.0
## Degrees of tilt per screen pixel of middle-mouse drag.
@export var tilt_drag: float = 0.35
## The tiny globe bends gentler from up there (its radius in metres).
@export var overlook_curve_radius: float = 42.0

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

## Whether the overlook is on (see `set_overlook`), how far it has flown up
## (0 down with the player, 1 all the way up), the free point it looks at, and
## the held tilt (degrees, + toward flat-on).
var overlook := false
## The full map shares the overlook flight, but has a fixed north-up destination.
## Keep its framing through descent without putting NPCs in build mode.
var map_open := false
var _map_extent := Vector2.ZERO
var _map_grid: WorldGrid
var overlook_weight := 0.0
var overlook_focus := Vector3.ZERO
var tilt := 0.0
## Where the overlook may pan (world XZ), set by whoever turns it on.
var overlook_bounds := Rect2()
## The globe as drawn right now: where the bend starts from, the way up the
## screen along the ground, and its radius (0 = flat).
var _curve_origin := Vector3.ZERO
var _curve_forward := Vector3.FORWARD
var _curve_radius := 0.0
var _drag_tilt := 0.0
var _dragging := false


func _ready() -> void:
	projection = PROJECTION_ORTHOGONAL
	size = zoom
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


## Fly up into the map overlook, looking down over `at` (default: where the
## view is now), panning within `bounds` (world XZ; empty = anywhere); or
## fly back down to the target.
func set_overlook(on: bool, at: Variant = null, bounds := Rect2()) -> void:
	if on and not overlook:
		overlook_focus = at if at is Vector3 else _focus
		overlook_bounds = bounds
	overlook = on
	if not on:
		_dragging = false
		_drag_tilt = 0.0


func showing_map() -> bool:
	return _map_extent != Vector2.ZERO


## Ease the world materials and pixel scale together during the flight.
func map_weight() -> float:
	return smoothstep(0.25, 0.94, overlook_weight) if showing_map() else 0.0


func set_map(on: bool, grid: WorldGrid, immediate := false) -> void:
	map_open = on
	if on:
		overlook_focus = grid.global_position
		_map_grid = grid
		_map_extent = Vector2(grid.width, grid.depth) * WorldGrid.TILE_SIZE
	elif immediate:
		_map_extent = Vector2.ZERO
		overlook_weight = 0.0
		size = zoom
		snap_to_target()


func _view_basis(k: float) -> Basis:
	var yaw := lerp_angle(_yaw, 0.0, k) if showing_map() else _yaw
	return Basis.from_euler(Vector3(deg_to_rad(current_pitch()), yaw, 0.0))


## The pitch the view is at now (degrees), overlook and tilt included.
func current_pitch() -> float:
	var k := smoothstep(0.0, 1.0, overlook_weight)
	return lerpf(pitch_degrees, -90.0 if showing_map() else overlook_pitch + tilt, k)


func _unhandled_input(event: InputEvent) -> void:
	if not overlook:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE:
		_dragging = event.pressed
		if not event.pressed:
			_drag_tilt = 0.0
	elif event is InputEventMouseMotion and _dragging:
		_drag_tilt = clampf(_drag_tilt - event.relative.y * tilt_drag, -tilt_range, tilt_range)


func _update_overlook(delta: float) -> void:
	var rising := overlook or map_open
	var speed := overlook_speed * (0.7 if showing_map() else 1.0)
	overlook_weight = move_toward(overlook_weight, 1.0 if rising else 0.0, speed * delta * (1.0 if rising else 1.4))
	if not rising and overlook_weight == 0.0:
		_map_extent = Vector2.ZERO
	if not overlook:
		tilt = lerpf(tilt, 0.0, 1.0 - exp(-tilt_spring * delta))
		return
	# Held tilt (keys or stick) moves it; let go and it springs back.
	var held := Input.get_axis("camera_tilt_down", "camera_tilt_up")
	if _dragging:
		tilt = lerpf(tilt, _drag_tilt, 1.0 - exp(-20.0 * delta))
	elif absf(held) > 0.1:
		tilt = clampf(tilt + held * tilt_speed * delta, -tilt_range, tilt_range)
	else:
		tilt = lerpf(tilt, 0.0, 1.0 - exp(-tilt_spring * delta))
	# Pan across the map with the movement controls, along the screen.
	var move := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if move.length() > 0.05:
		var flat := Basis(Vector3.UP, _yaw) * Vector3(move.x, 0.0, move.y)
		overlook_focus += flat * overlook_pan * (overlook_zoom / 18.0) * delta
	if overlook_bounds.has_area():
		overlook_focus.x = clampf(overlook_focus.x, overlook_bounds.position.x, overlook_bounds.end.x)
		overlook_focus.z = clampf(overlook_focus.z, overlook_bounds.position.y, overlook_bounds.end.y)


func _process(delta: float) -> void:
	if not showing_map() and Input.is_action_just_pressed("camera_rotate_left"):
		_yaw_goal -= deg_to_rad(rotate_step_degrees)
	if not showing_map() and Input.is_action_just_pressed("camera_rotate_right"):
		_yaw_goal += deg_to_rad(rotate_step_degrees)
	_yaw = lerp_angle(_yaw, _yaw_goal, 1.0 - exp(-rotate_speed * delta))

	_update_overlook(delta)
	var k := smoothstep(0.0, 1.0, overlook_weight)
	var b := _view_basis(k)
	var target_pos := _target_position() if target else Vector3.ZERO
	if target:
		_focus = _focus.lerp(target_pos, 1.0 - exp(-follow_speed * delta))
		_update_drift(delta, b)
	if showing_map():
		var viewport := get_viewport().get_visible_rect().size
		var fit := maxf(_map_extent.y, _map_extent.x * viewport.y / viewport.x)
		size = zoom * pow(fit / (0.86 * zoom), k)
	else:
		size = lerpf(zoom, overlook_zoom, k)
	_update_transform(k, b, target_pos)


## Eases the idle drift in once the target has stood still for drift_delay,
## and back out quickly when it moves. Two slow, unrelated sweeps across and
## one up/down, so it never visibly repeats.
func _update_drift(delta: float, b: Basis) -> void:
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
	drift_offset = (b.x * across * drift_amount.x + b.y * up * drift_amount.y) * smoothstep(0.0, 1.0, _drift_weight)


func _update_transform(k := NAN, b: Variant = null, target_pos: Variant = null) -> void:
	if is_nan(k):
		k = smoothstep(0.0, 1.0, overlook_weight)
	var basis: Basis = b if b is Basis else _view_basis(k)
	var tpos: Vector3 = target_pos if target_pos is Vector3 else (_target_position() if target else Vector3.ZERO)
	var look := (_focus + drift_offset).lerp(overlook_focus, k)
	var cam_pos := look + basis.z * distance
	snap_offset = Vector2.ZERO
	var view_height := float(get_viewport().get_visible_rect().size.y)
	var texel := size / view_height if view_height > 0.0 else 0.0

	if pixel_snap and texel > 0.0:
		# Use the same interpolated anchor as the follow calculation. Snapping
		# in world space instead shifts the target's sampling grid every frame.
		# Up in the overlook (no player on screen) the world is the anchor.
		var lag := look - tpos if target and k <= 0.0 else look
		var pixels := Vector2(lag.dot(basis.x), lag.dot(basis.y)) / texel
		snap_offset = pixels - pixels.round()
		cam_pos -= (basis.x * snap_offset.x + basis.y * snap_offset.y) * texel

	global_transform = Transform3D(basis, cam_pos)
	# Keep the bend centred on the rendered view.
	_update_world_curve(basis, cam_pos - basis.z * distance, k, texel, tpos)
	# Keep the depth range snug around the visible world for depth precision on the tiny globe.
	near = maxf(0.05, distance - 25.0 - 10.0 * k)
	far = distance + 50.0


func _update_world_curve(b: Basis, origin: Vector3, k: float, texel: float, target_pos: Vector3) -> void:
	var style := Vector4(0.0, 0.0, 1.0, 1.0)
	if showing_map():
		style = Vector4(map_weight(), overlook_focus.y, _map_grid.level_height, _map_grid.stair_count())
	RenderingServer.global_shader_parameter_set("map_view", style)
	_curve_origin = origin
	_curve_forward = Vector3(-b.z.x, 0.0, -b.z.z).normalized()
	RenderingServer.global_shader_parameter_set("curve_origin", _curve_origin)
	RenderingServer.global_shader_parameter_set("curve_forward", _curve_forward)
	_curve_radius = lerpf(world_curve_radius, overlook_curve_radius, k) if world_curve_enabled else 0.0
	if showing_map() and _curve_radius > 0.0:
		_curve_radius = _curve_radius / (1.0 - k) if k < 0.999 else 0.0
	RenderingServer.global_shader_parameter_set("curve_radius", _curve_radius)
	RenderingServer.global_shader_parameter_set("camera_back", b.z)
	RenderingServer.global_shader_parameter_set("main_camera_position", global_position)
	# Metres per low-res pixel (orthographic), for pixel-wide outlines.
	if texel > 0.0:
		RenderingServer.global_shader_parameter_set("pixel_world_size", texel)
	if target:
		RenderingServer.global_shader_parameter_set("player_position", target_pos)


## Where a point of the (flat) world is drawn on the tiny globe: the shaders'
## curve_point (world_curve.gdshaderinc), less its touch-up along the crest.
func bend(point: Vector3) -> Vector3:
	if _curve_radius <= 0.0:
		return point
	var rel := point - _curve_origin
	var along := rel.dot(_curve_forward)
	var up := rel.y + _curve_radius
	var round_it := along / _curve_radius
	return point + _curve_forward * (sin(round_it) * up - along) + Vector3.UP * (cos(round_it) * up - up)


## The point of the (flat) world that's drawn at `drawn`: bend, undone.
func unbend(drawn: Vector3) -> Vector3:
	if _curve_radius <= 0.0:
		return drawn
	var rel := drawn - _curve_origin
	var along := rel.dot(_curve_forward)
	var up := rel.y + _curve_radius
	return drawn + _curve_forward * (atan2(along, up) * _curve_radius - along) + Vector3.UP * (Vector2(along, up).length() - up)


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
	quad.material_override = mat
	add_child(quad)
	var env := get_world_3d().environment if get_world_3d() else null
	if env:
		sync_fog(env)


## Fade the world's outline into the fog as the environment does (LightingRig
## calls this when it changes the fog).
func sync_fog(env: Environment) -> void:
	var quad := get_node_or_null("ScreenOutline") as MeshInstance3D
	if quad == null or not env.fog_enabled:
		return
	var mat := quad.material_override as ShaderMaterial
	mat.set_shader_parameter("fog_begin", env.fog_depth_begin)
	mat.set_shader_parameter("fog_end", env.fog_depth_end)


## Where the target is drawn this frame: physics moves it in 60 Hz ticks, and
## physics interpolation smooths the drawn position between them. While a
## character lies limp (or flopped down) the camera follows its body (the
## hips), not the spot it was knocked from, so it doesn't tumble off screen;
## getting up puts the character back where the hips are, so the camera
## carries straight on.
func _target_position() -> Vector3:
	var motor := target as CharacterMotor
	if motor and motor.ragdoll and (motor.ragdoll.limp or motor.lying):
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
