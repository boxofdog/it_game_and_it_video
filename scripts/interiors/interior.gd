class_name Interior
extends Node3D
## A room the player can be inside (see InteriorTransit).
##
## Expected children:
##  - Entry: a Marker3D where the player appears, facing its -Z.
##  - Exit: an Area3D the player walks into to leave; its +Z points out.
##  - Walls: any wall pieces. A wall whose outward side faces the camera
##    stops drawing (it still casts shadows and blocks), so the room reads
##    as a cutaway from any camera turn. Windows (InteriorWindow) on a wall
##    go with it, and stop rendering while it's cut.
## Everything drawn here sits on InteriorTransit.INDOOR_LAYER, out of the sun.

## The camera uses this while the player is inside (black surround, no fog).
@export var environment: Environment
## How squarely the player must steer out through Exit (1 = dead on).
@export_range(0.0, 1.0, 0.05) var push_needed := 0.5
## A wall is cut away once its outward side faces the camera this much.
@export_range(-1.0, 1.0, 0.05) var cut_facing := 0.2

@onready var _exit: Area3D = $Exit
@onready var _walls: Node3D = $Walls


func _ready() -> void:
	for geo: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false):
		geo.layers = InteriorTransit.INDOOR_LAYER


## Point every window's view out from the matching spot on `house`.
func view_from(house: Node3D) -> void:
	for w: InteriorWindow in windows():
		w.look_from(house.global_transform, global_transform)


func windows() -> Array[InteriorWindow]:
	var found: Array[InteriorWindow] = []
	for n in find_children("*", "InteriorWindow", true, false):
		found.append(n)
	return found


func entry_transform() -> Transform3D:
	return ($Entry as Node3D).global_transform


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		cut_walls(cam.global_basis.z)


## Hide the walls between `camera_back` (the camera's +Z) and the room.
func cut_walls(camera_back: Vector3) -> void:
	var back := Vector3(camera_back.x, 0.0, camera_back.z).normalized()
	for wall in _walls.get_children():
		var geo := wall as GeometryInstance3D
		if geo == null:
			continue
		var out := geo.global_position - global_position
		out.y = 0.0
		var facing := out.normalized().dot(back) > cut_facing
		geo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if facing else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for w: InteriorWindow in geo.find_children("*", "InteriorWindow", true, false):
			if w.visible == facing:
				w.set_shown(not facing)


## Whether a wall is cut away now.
func is_cut(wall: GeometryInstance3D) -> bool:
	return wall.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


func _physics_process(_delta: float) -> void:
	var out := _exit.global_basis.z
	out.y = 0.0
	for body in _exit.get_overlapping_bodies():
		var motor := body as CharacterMotor
		if motor and motor.is_in_group("player") and not motor.frozen and motor.move_direction.dot(out.normalized()) > push_needed:
			var transit := InteriorTransit.find_or_make(self)
			if transit.inside == self and not transit.is_busy():
				transit.leave(motor)
			return
