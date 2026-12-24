class_name InteriorTransit
extends Node
## Takes the player through a door into a house's interior and back out.
##
## The screen dips to black, the interior is built far off the map at
## `interior_origin`, the player steps in at its Entry marker and the camera
## takes the interior's own Environment (black surround, no fog). Indoors the
## tiny globe is flat (a room's big flat faces would sag between their corner
## vertices) and the sun is off, so a room needs no ceiling and only its own
## lights reach it. Leaving reverses it all and puts the player outside the
## door they came in by, facing out. One interior exists at a time and is
## freed on the way out. The Imp can also soak in through the door, as the pool
## his wisp splashed into on it (VoidBlanket, which carries on from `entered`).
##
## Doors find it with `InteriorTransit.find_or_make()`, so any level with a
## house gets one without adding it to the scene.

signal entered(interior: Interior)
signal left

const GROUP := &"interior_transit"

## Where interiors are built: off the map, beyond the camera's far plane from
## anything outside.
@export var interior_origin := Vector3(0, 0, 400)
## Seconds to dip to black and to come back.
@export var fade_out_time := 0.25
@export var fade_in_time := 0.3

## The interior the player is in, or null outside.
var inside: Interior
var _door: HouseDoor
var _busy := false
var _suns: Array[DirectionalLight3D] = []
var _curved := true


## The transit for `near`'s world, made in its viewport (the game view's
## SubViewport, where the camera is) if there isn't one yet.
static func find_or_make(near: Node) -> InteriorTransit:
	var found := near.get_tree().get_first_node_in_group(GROUP) as InteriorTransit
	if found:
		return found
	found = InteriorTransit.new()
	found.name = "InteriorTransit"
	near.get_viewport().add_child(found)
	return found


## Whether the player's outside, in `near`'s world, and not on the way in or out.
static func outdoors(near: Node) -> bool:
	var transit := near.get_tree().get_first_node_in_group(GROUP) as InteriorTransit
	return transit == null or not (transit.inside or transit._busy)


func _enter_tree() -> void:
	add_to_group(GROUP)


func is_busy() -> bool:
	return _busy


## Go in through `door`: he's in the room, free to move, or `seeping` he's a
## pool on its door and stays frozen for VoidBlanket to let go. Await it.
func enter(door: HouseDoor, player: CharacterMotor, seeping := false) -> void:
	if _busy or inside:
		return
	_busy = true
	player.frozen = true
	await _cover()
	inside = door.interior_scene.instantiate() as Interior
	inside.position = interior_origin
	add_child(inside)
	_door = door
	_place(player, inside.threshold_transform() if seeping else inside.entry_transform())
	_set_outdoors(player, false, inside.environment)
	entered.emit(inside)
	await _uncover()
	if not seeping:
		player.frozen = false
	_busy = false


## Step back out the door the player came in by. Await it.
func leave(player: CharacterMotor) -> void:
	if _busy or not inside:
		return
	_busy = true
	player.frozen = true
	await _cover()
	_place(player, _door.outside_transform())
	_set_outdoors(player, true, null)
	inside.queue_free()
	inside = null
	_door = null
	left.emit()
	await _uncover()
	player.frozen = false
	_busy = false


## Drop out of the interior on the spot, without moving the player or a fade
## (the debug menu's teleports call this before they move them).
func abandon(player: CharacterMotor) -> void:
	if not inside or _busy:
		return
	_set_outdoors(player, true, null)
	inside.queue_free()
	inside = null
	_door = null
	left.emit()


func _place(player: CharacterMotor, at: Transform3D) -> void:
	player.teleport(at.origin + Vector3.UP * 0.05)
	var ahead := -at.basis.z
	player.facing_yaw = atan2(-ahead.x, -ahead.z)
	var cam := player.get_viewport().get_camera_3d()
	if cam and cam.has_method("snap_to_target"):
		cam.snap_to_target()


## Indoors: the room's environment, no sun, a flat world. Outdoors: back again.
func _set_outdoors(player: CharacterMotor, outdoors: bool, env: Environment) -> void:
	var cam := player.get_viewport().get_camera_3d()
	if cam:
		cam.environment = env
		if &"world_curve_enabled" in cam:
			if not outdoors:
				_curved = cam.get(&"world_curve_enabled")
			cam.set(&"world_curve_enabled", _curved if outdoors else false)
	if outdoors:
		for sun in _suns:
			if is_instance_valid(sun):
				sun.visible = true
		_suns.clear()
		return
	for sun: DirectionalLight3D in get_viewport().find_children("*", "DirectionalLight3D", true, false):
		if sun.visible and not inside.is_ancestor_of(sun):
			sun.visible = false
			_suns.append(sun)


func _screen() -> Node:
	return get_tree().get_first_node_in_group("death_screen")


func _cover() -> void:
	var s := _screen()
	if s and s.has_method("cover"):
		await s.cover(fade_out_time)
	else:
		await get_tree().physics_frame


func _uncover() -> void:
	var s := _screen()
	if s and s.has_method("uncover"):
		await s.uncover(fade_in_time)
	else:
		await get_tree().physics_frame
