extends Node
## Steers the parent CharacterMotor from player input. Movement is relative to
## the camera, so "up" always means up the screen. Input bindings live in
## project.godot. He looks where you point, independent of where he goes:
## at whatever is under the mouse, or along the right stick (whichever was
## used last). The pick-up button picks up or drops an item and the action
## button uses the one held (ItemHolder). Also handles what happens when the
## player drowns.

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
## He stops following a cursor left still this long (seconds), or one moved
## off the game's window, and looks where he's going; moving it back picks
## it up again.
@export var cursor_idle_time := 4.0
## How far out (m) the right stick points his gaze.
@export var stick_look_distance := 4.0
## He looks this high (m) above the ground under the cursor, so a cursor
## close by doesn't have him staring at his toes.
@export var look_height := 0.5
## Looking up and down goes by the screen, not the ground (proposal): the
## cursor above his head on screen has him look up, below it down (the
## right stick's up and down the same), whichever way he's facing, so his
## eyes always go toward it. `gaze_reach` is how far (a share of half the
## screen's height) the cursor must be for the full `gaze_up` / `gaze_down`
## (degrees); the head takes part of it and the eyes the rest.
@export var gaze_up := 22.0
@export var gaze_down := 28.0
@export var gaze_reach := 0.8
## He'd rather look ahead the way he's going than crane for the cursor when
## it's (each a range he eases across, so nothing ever snaps):
## - close by him on the ground (metres),
## - over his head on screen, right in front of it or just behind, where
##   "what's under the cursor" is ambiguous (head radii from its middle),
## - round behind him (degrees off where he's facing).
@export var look_dead_zone := Vector2(0.4, 0.9)
@export var head_zone := Vector2(0.9, 1.8)
@export var behind_zone := Vector2(125.0, 168.0)
## Turning, he looks where he's heading before his body comes round: "ahead"
## is his heading, not his facing (CharacterMotor.heading_lead), and with no
## cursor to follow his head and eyes turn into the turn by this share of it,
## at most `lead_max` degrees. A cursor he's locked onto is never pulled away:
## the lead only moves the point he eases back to.
@export var lead_share := 1.0
@export var lead_max := 70.0

## The character the input drives: the Imp (this node's parent, the player)
## unless drive() hands it to another (the debug menu's villager control).
@onready var motor: CharacterMotor = get_parent()
@onready var imp: CharacterMotor = get_parent()

## A picker is up: he doesn't look along the right stick (it picks a slot),
## the arrows turn its drum and not him, and he stands still if it says so.
var picking := false
var held_still := false

@onready var _modes := get_node(^"/root/InputMode")
var _spawn_point: Vector3
var _stick_last := false
var _cursor_still := 0.0
var _mouse_inside := true
var _ray := PhysicsRayQueryParameters3D.new()


func _ready() -> void:
	motor.add_to_group("player")
	_spawn_point = motor.global_position
	motor.drowned.connect(_on_drowned)
	get_window().mouse_entered.connect(func() -> void: _mouse_inside = true)
	get_window().mouse_exited.connect(func() -> void: _mouse_inside = false)


## Drive `who` (null for the Imp) with the player's input, and point the
## camera at it. The one let go stands still. The Imp stays the player either
## way (only he can be hurt, drown or throw a tantrum as the player).
func drive(who: CharacterMotor) -> void:
	who = who if who else imp
	if who == motor:
		return
	motor.move_direction = Vector3.ZERO
	motor.sprinting = false
	if motor.visual:
		motor.visual.set_head_look()
	motor = who
	var cam := get_viewport().get_camera_3d()
	if cam and "target" in cam:
		cam.target = who
		if cam.has_method("snap_to_target"):
			cam.snap_to_target()


func _physics_process(delta: float) -> void:
	_cursor_still += delta
	var input := Vector2.ZERO if held_still else Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if picking and (Input.is_action_pressed("picker_up") or Input.is_action_pressed("picker_down")):
		input.y = 0.0
	var cam := motor.get_viewport().get_camera_3d()
	var cam_yaw := cam.global_rotation.y if cam else 0.0
	motor.move_direction = Basis(Vector3.UP, cam_yaw) * Vector3(input.x, 0, input.y)
	# The pad's sprint button and right stick are the same thumb's: he keeps
	# running while it picks.
	motor.sprinting = Input.is_action_pressed("sprint") or (picking and _modes.pad and motor.sprinting)
	_update_look(cam, cam_yaw)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and not event.relative.is_zero_approx():
		_cursor_still = 0.0
		_mouse_inside = true
		if mouse_look:
			_stick_last = false


func _unhandled_input(event: InputEvent) -> void:
	var pick := event.is_action_pressed(&"pick_up")
	var use := event.is_action_pressed(&"use_item")
	if not (pick or use) or get_tree().paused:
		return
	var placer := get_tree().get_first_node_in_group(&"entity_placer") as EntityPlacer
	if placer and placer.is_placing():
		return  # those buttons place and cancel
	if motor.hands.act() if use else _pick_up():
		get_viewport().set_input_as_handled()


## The pick-up button: put down what's in his hand, or else stash what's in
## reach, each his own way (the Imp a VoidStash, a villager a Pocket).
func _pick_up() -> bool:
	var stash := motor.get_node_or_null(^"Stash")
	if motor.hands.held or stash == null:
		return motor.hands.pick_up_or_drop()
	return stash.pick_up()


func _heading_lead_deg() -> float:
	return clampf(rad_to_deg(motor.heading_lead) * lead_share, -lead_max, lead_max)


func _update_look(cam: Camera3D, cam_yaw: float) -> void:
	var v := motor.visual
	if v == null:
		return
	if v.channel_target is Vector3 and v.channel > 0.1:
		v.look_at_point(v.channel_target)  # eyes on what he's moving with his powers
		return
	if motor.frozen:
		if not motor.lying:  # (Flop has his head)
			v.set_head_look()
		return
	if motor.watch_point is Vector3:
		v.look_at_point(motor.watch_point)  # eyes on whoever he's just turned to face
		return
	var lead := _heading_lead_deg()
	var stick := Vector2.ZERO if picking else Input.get_vector("look_left", "look_right", "look_forward", "look_back")
	if stick.length() > 0.3:
		_stick_last = true
		var out := Basis(Vector3.UP, cam_yaw) * Vector3(stick.x, 0, stick.y).normalized()
		var eyes := _eyes()
		# Through the same easing as the cursor, so straight behind him he
		# looks ahead (never cranks his head round), then tilted by the
		# stick's up/down.
		var aim := _cursor_target(eyes, motor.global_position + out * stick_look_distance + Vector3.UP * look_height, 1.0, lead)
		v.look_at_point(_tilt(eyes, aim, stick.y * stick.length()))
		return
	if _stick_last or not mouse_look or not _mouse_inside or _cursor_still >= cursor_idle_time \
			or cam == null or DisplayServer.get_name() == "headless" or not get_window().has_focus():
		v.set_head_look(0.0, lead)
		return
	var vp := motor.get_viewport()
	var at := vp.get_mouse_position()
	var rect := vp.get_visible_rect()
	if not rect.has_point(at):
		v.set_head_look(0.0, lead)
		return
	_track_cursor(cam, at, lead, rect)


## Whether he's following the mouse: cursor look on, the cursor on the
## window and moved within `cursor_idle_time`.
func cursor_active() -> bool:
	if not mouse_look or not _mouse_inside or _cursor_still >= cursor_idle_time:
		return false
	var vp := motor.get_viewport()
	return vp.get_visible_rect().has_point(vp.get_mouse_position())


func _track_cursor(cam: Camera3D, at: Vector2, lead := 0.0, rect: Variant = null) -> void:
	var v := motor.visual
	var view_rect: Rect2 = rect if rect is Rect2 else motor.get_viewport().get_visible_rect()
	var target = _point_under_mouse(cam, at, view_rect)
	if target == null:
		v.set_head_look(0.0, lead)
		return
	var eyes := _eyes()
	var off := _cursor_off_head(cam, eyes, at)
	var aim := _cursor_target(eyes, target + Vector3.UP * look_height, off, lead)
	# Up/down: how far the cursor is below (+) or above (-) his head on screen.
	var half := view_rect.size.y * 0.5
	var below := (at.y - cam.unproject_position(eyes).y) / maxf(half * gaze_reach, 1.0)
	v.look_at_point(_tilt(eyes, aim, below))


func _eyes() -> Vector3:
	return motor.visual.get_eye_position() if motor.visual else motor.global_position + Vector3.UP


## The point he looks at, raised or lowered so the gaze tilts by `amount`
## (-1 fully up .. +1 fully down; eased in, so small moves near the middle
## stay gentle and the ends never kick).
func _tilt(eyes: Vector3, aim: Vector3, amount: float) -> Vector3:
	var t := clampf(amount, -1.0, 1.0)
	var eased := signf(t) * sin(absf(t) * PI * 0.5)
	var degrees := gaze_down * eased if eased > 0.0 else gaze_up * eased
	var d := aim - eyes
	var flat := maxf(Vector2(d.x, d.z).length(), 1.0)
	return Vector3(aim.x, eyes.y - tan(deg_to_rad(degrees)) * flat, aim.z)


func _cursor_target(eyes: Vector3, point: Vector3, off_head: float, lead_deg := NAN) -> Vector3:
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
	var lead := _heading_lead_deg() if is_nan(lead_deg) else lead_deg
	var heading := Basis(Vector3.UP, motor.facing_yaw + deg_to_rad(lead))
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
func _point_under_mouse(cam: Camera3D, at: Vector2, view_rect: Variant = null):
	var rect: Rect2 = view_rect if view_rect is Rect2 else motor.get_viewport().get_visible_rect()
	if not rect.has_point(at):
		return null
	var from := cam.project_ray_origin(at)
	var dir := cam.project_ray_normal(at)
	_ray.from = from
	_ray.to = from + dir * 200.0
	_ray.exclude = [motor.get_rid()]
	var hit := motor.get_world_3d().direct_space_state.intersect_ray(_ray)
	if hit:
		return hit.position
	return Plane(Vector3.UP, motor.global_position.y).intersects_ray(from, dir)


func _on_drowned() -> void:
	var v := imp.visual
	var sink := create_tween()
	if v:
		sink.tween_property(v, "position:y", -1.3, 1.2).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	var screen := get_tree().get_first_node_in_group("death_screen")
	if screen:
		await screen.fade_out(DROWN_MESSAGE)
	else:
		await sink.finished
	imp.teleport(_spawn_point)
	if imp.visual:
		imp.visual.position.y = 0.0
	var cam := imp.get_viewport().get_camera_3d()
	if cam and cam.has_method("snap_to_target"):
		cam.snap_to_target()
	if screen:
		await screen.fade_in()
	imp.frozen = false
