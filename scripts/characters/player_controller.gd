extends Node
## Steers the parent CharacterMotor from player input. Movement is relative to
## the camera, so "up" always means up the screen. Input bindings live in
## project.godot. He looks where you point, independent of where he goes:
## at whatever is under the mouse, or along the right stick (whichever was
## used last). Also handles what happens when the player drowns.

## PLACEHOLDER TEXT: shown on the death screen. Replace with the real reason!
const DROWN_MESSAGE := "You went too deep..."

signal mouse_look_changed(enabled: bool)

## Runtime settings hook. Right-stick look is independent.
@export var mouse_look := true:
	set(enabled):
		if mouse_look == enabled:
			return
		mouse_look = enabled
		_stick_last = false
		if is_node_ready() and motor.visual:
			motor.visual.set_head_look()
		mouse_look_changed.emit(enabled)
## How far out (m) the right stick points his gaze: a nudge looks near him
## (down at the ground), a full push far out (up a little).
@export var stick_look_distance := Vector2(1.2, 6.5)
## Looking up and down at flat ground (proposal): close by he looks down at
## the spot itself, easing level by `gaze_level` metres out, then lifts his
## gaze with distance, up to `gaze_up_degrees` above level at `gaze_far`
## metres, as if looking off into the distance. One smooth curve, so moving
## the cursor never jerks his head. Something standing up off the ground (a
## wall, a tree) he looks at directly, so he looks up at what's tall.
@export var gaze_level := 2.5
@export var gaze_far := 6.5
@export var gaze_up_degrees := 18.0
## The steepest he looks down at the ground right by him (radians, soft).
@export var gaze_down_max := deg_to_rad(45.0)
## He'd rather look ahead the way he's going than crane for the cursor when
## it's (each a range he eases across, so nothing ever snaps):
## - close by him on the ground (metres),
## - over his head on screen, right in front of it or just behind, where
##   "what's under the cursor" is ambiguous (head radii from its middle),
## - round behind him (degrees off where he's facing).
@export var look_dead_zone := Vector2(0.1, 0.6)
@export var head_zone := Vector2(0.9, 1.8)
@export var behind_zone := Vector2(125.0, 168.0)
## Turning, he looks where he's heading before his body comes round: "ahead"
## is his heading, not his facing (CharacterMotor.heading_lead), and with no
## cursor to follow his head and eyes turn into the turn by this share of it,
## at most `lead_max` degrees. A cursor he's locked onto is never pulled away:
## the lead only moves the point he eases back to.
@export var lead_share := 1.0
@export var lead_max := 70.0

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
	if mouse_look and event is InputEventMouseMotion and not event.relative.is_zero_approx():
		_stick_last = false


func _update_look(cam: Camera3D, cam_yaw: float) -> void:
	var v := motor.visual
	if v == null:
		return
	if motor.frozen:
		v.set_head_look()
		return
	var lead := clampf(rad_to_deg(motor.heading_lead) * lead_share, -lead_max, lead_max)
	var stick := Input.get_vector("look_left", "look_right", "look_forward", "look_back")
	if stick.length() > 0.3:
		_stick_last = true
		var out := Basis(Vector3.UP, cam_yaw) * Vector3(stick.x, 0, stick.y).normalized()
		var reach := lerpf(stick_look_distance.x, stick_look_distance.y, smoothstep(0.3, 1.0, stick.length()))
		v.look_at_point(gaze_point(_eyes(), motor.global_position + out * reach))
		return
	if _stick_last or not mouse_look or cam == null or DisplayServer.get_name() == "headless" or not get_window().has_focus():
		v.set_head_look(0.0, lead)
		return
	_track_cursor(cam, motor.get_viewport().get_mouse_position(), lead)


func _track_cursor(cam: Camera3D, at: Vector2, lead := 0.0) -> void:
	var v := motor.visual
	var target = _point_under_mouse(cam, at)
	if target == null:
		v.set_head_look(0.0, lead)
		return
	var eyes := _eyes()
	var off := _cursor_off_head(cam, eyes, at)
	v.look_at_point(_cursor_target(eyes, gaze_point(eyes, target), off))


func _eyes() -> Vector3:
	var head := motor.visual.get_attachment(CharacterVisual.ATTACH_NECK) if motor.visual else null
	return head.global_position + Vector3.UP * 0.3 if head else motor.global_position + Vector3.UP


## Where to look for a point picked on the ground (or on something standing
## on it): see `gaze_level`. Close by, the spot itself (down); out at
## `gaze_level`, level with his eyes; beyond, rising to `gaze_up_degrees`.
func gaze_point(eyes: Vector3, picked: Vector3) -> Vector3:
	var flat := Vector2(picked.x - eyes.x, picked.z - eyes.z).length()
	var ground := motor.global_position.y
	var down := atan2(eyes.y - ground, maxf(flat, 0.01))  # the angle down to the ground there
	down = gaze_down_max * tanh(down / gaze_down_max)  # right by his feet: a deep nod, not a stare
	var angle := lerpf(down, 0.0, smoothstep(0.0, gaze_level, flat))
	angle -= deg_to_rad(gaze_up_degrees) * smoothstep(gaze_level, gaze_far, flat)
	var on_ground := Vector3(picked.x, eyes.y - tan(angle) * flat, picked.z)
	# Standing up off the ground: look at it as it is.
	return on_ground.lerp(picked, smoothstep(0.3, 0.8, picked.y - ground))


func _cursor_target(eyes: Vector3, point: Vector3, off_head: float) -> Vector3:
	var facing := Basis(Vector3.UP, motor.facing_yaw)
	var d := facing.inverse() * (point - eyes)
	var flat := Vector2(d.x, d.z).length()
	var yaw := atan2(-d.x, -d.z)
	var keen := off_head * smoothstep(look_dead_zone.x, look_dead_zone.y, flat)
	keen *= 1.0 - smoothstep(behind_zone.x, behind_zone.y, absf(rad_to_deg(yaw)))
	# Blend angles, so distant points behind him can't drag the target
	# through his head. Ease back to a point ahead at eye height: ahead the
	# way he's heading, which leads his facing through a turn. Fully keen,
	# this is exactly the cursor, whichever way is "ahead".
	var heading := Basis(Vector3.UP, motor.facing_yaw + deg_to_rad(clampf(rad_to_deg(motor.heading_lead) * lead_share, -lead_max, lead_max)))
	var dh := heading.inverse() * (point - eyes)
	var pitch := atan2(d.y, flat)
	var aim := Basis.from_euler(Vector3(pitch, atan2(-dh.x, -dh.z), 0.0) * keen)
	return eyes + heading * aim * Vector3.FORWARD * lerpf(3.0, d.length(), keen)


## 0 with the cursor over his head on screen, rising to 1 clear of it.
func _cursor_off_head(cam: Camera3D, centre: Vector3, cursor: Vector2) -> float:
	var at := cam.unproject_position(centre)
	var radius := at.distance_to(cam.unproject_position(centre + cam.global_basis.x * 0.3))
	var off := cursor.distance_to(at) / maxf(radius, 1.0)
	return smoothstep(head_zone.x, head_zone.y, off)


## Resolve one viewport sample for both picking and the head dead zone.
func _point_under_mouse(cam: Camera3D, at: Vector2):
	if not motor.get_viewport().get_visible_rect().has_point(at):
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
