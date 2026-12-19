class_name InteriorTransit
extends Node
## Takes the player through a door into a house's interior and back out.
##
## The screen dips to black, the interior is built far off the map at
## `interior_origin`, the player steps in at its Entry marker and the camera
## takes the interior's own Environment (black surround, no fog). Indoors the
## tiny globe is flat (a room's big flat faces would sag between their corner
## vertices), and the room and the player move to INDOOR_LAYER, which the sun
## skips: a room needs no ceiling and only its own lights reach it, while the
## world outside stays sunlit for its windows (InteriorWindow). Leaving reverses it all and puts the player outside the
## door they came in by, facing out. One interior exists at a time and is
## freed on the way out.
##
## Doors find it with `InteriorTransit.find_or_make()`, so any level with a
## house gets one without adding it to the scene.

signal entered(interior: Interior)
signal left

const GROUP := &"interior_transit"
## Render layer of everything indoors (the room, and the player while in it).
const INDOOR_LAYER := 1 << 18
## While indoors the sun moves to this layer, which windows don't see; they
## get a shadowless copy instead (see `window_shadows`).
const SUN_LAYER := 1 << 17

## Where interiors are built: off the map, beyond the camera's far plane from
## anything outside.
@export var interior_origin := Vector3(0, 0, 400)
## Seconds to dip to black and to come back.
@export var fade_out_time := 0.25
@export var fade_in_time := 0.3
## Sun shadows in the views through windows. Each window then re-renders the
## sun's shadow maps for itself, which costs about as much as a frame outdoors
## (measured with tools/capture/capture_windows.gd); without, a window costs
## about a tenth of that, and at a window's few pixels shadows barely show.
@export var window_shadows := false

## The interior the player is in, or null outside.
var inside: Interior
var _door: HouseDoor
var _busy := false
var _suns: Dictionary = {}  # DirectionalLight3D -> its cull mask outdoors
var _player_layers: Dictionary = {}  # GeometryInstance3D -> its layers outdoors
var _sun_layers: Dictionary = {}  # DirectionalLight3D -> its layers outdoors
var _window_suns: Array[DirectionalLight3D] = []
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


func _enter_tree() -> void:
	add_to_group(GROUP)


func is_busy() -> bool:
	return _busy


## Go in through `door`. Await it.
func enter(door: HouseDoor, player: CharacterMotor) -> void:
	if _busy or inside:
		return
	_busy = true
	player.frozen = true
	await _cover()
	inside = door.interior_scene.instantiate() as Interior
	inside.position = interior_origin
	add_child(inside)
	inside.view_from(door.house())
	_door = door
	_place(player, inside.entry_transform())
	_set_outdoors(player, false, inside.environment)
	entered.emit(inside)
	await _uncover()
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
		for sun: Variant in _suns:
			if is_instance_valid(sun):
				(sun as DirectionalLight3D).light_cull_mask = _suns[sun]
		for geo: Variant in _player_layers:
			if is_instance_valid(geo):
				(geo as GeometryInstance3D).layers = _player_layers[geo]
		for sun: Variant in _sun_layers:
			if is_instance_valid(sun):
				(sun as DirectionalLight3D).layers = _sun_layers[sun]
		for copy in _window_suns:
			if is_instance_valid(copy):
				copy.queue_free()
		_suns.clear()
		_player_layers.clear()
		_sun_layers.clear()
		_window_suns.clear()
		return
	for sun: DirectionalLight3D in get_viewport().find_children("*", "DirectionalLight3D", true, false):
		if not inside.is_ancestor_of(sun):
			_suns[sun] = sun.light_cull_mask
			sun.light_cull_mask &= ~INDOOR_LAYER
			if not window_shadows and sun.visible and sun.shadow_enabled and not inside.windows().is_empty():
				_shadowless_copy_for_windows(sun)
	for geo: GeometryInstance3D in player.find_children("*", "GeometryInstance3D", true, false):
		_player_layers[geo] = geo.layers
		geo.layers = INDOOR_LAYER


## Windows' cameras leave out SUN_LAYER: put the sun there and give them a
## copy of it without shadows.
func _shadowless_copy_for_windows(sun: DirectionalLight3D) -> void:
	var copy := sun.duplicate(0) as DirectionalLight3D
	copy.name = sun.name + "ForWindows"
	copy.shadow_enabled = false
	sun.add_sibling(copy)
	copy.global_transform = sun.global_transform
	_sun_layers[sun] = sun.layers
	sun.layers = SUN_LAYER
	_window_suns.append(copy)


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
