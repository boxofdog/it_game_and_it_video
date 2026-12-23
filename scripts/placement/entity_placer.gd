class_name EntityPlacer
extends Node3D
## The entity placement suite (proposal, awaiting owner review): how the Imp
## puts things into the world. `begin(kind)` picks up a kind of world object
## (one of WorldObjects.scenes) as a see-through purple ghost that takes the
## mouse cursor's place: the cursor hides and the ghost follows whatever is
## under it, snapped to its tile (pointing at the side of something puts it in
## the tile beside). On a gamepad (InputMode.pad) the left stick slides it over
## the ground instead, no further than he can reach or the screen shows. It
## tints red where it can't go: out of the Imp's reach, somewhere WorldObjects
## won't take it (taken, reserved, a tree, uneven or unsuitable ground), or
## where a character stands. Meanwhile the Imp is frozen in place, moving it
## with his powers: arms held out toward it, trembling, eyes on it, turning on
## the spot to keep it in front of him (see GlbCharacterVisual's channel). Confirm (`place_confirm`) and it's placed
## for good through the grid's WorldObjects (saved with the world), landing
## solid with a thunk; cancel (`place_cancel`) to let it go.
##
## Structures (WorldObjects.STRUCTURES: ponds, later houses, bridges, the
## patron's pool) are placed from the map overlook instead: the camera flies
## up to look down over the map (IsoCamera.set_overlook; pan with the
## movement controls, tilt while held, springing back; on a gamepad the ghost
## stays in the middle of the view), the Imp is hidden
## and there's no reach limit. Kinds sunk into the ground (WorldObjects.
## INSETS) show their ghost through the ground over them. Clicking on a spot
## where only villagers are in the way shoos them: they jump, startled, and
## scurry off (VillagerBrain.scurry); click again once they're clear.

signal placement_started(kind: String)
signal placed(id: String, body: Node3D)
signal cancelled
## Villagers were shooed off the spot (from the overlook).
signal shooed(villagers: Array)

const GHOST_SHADER := preload("res://shaders/placement_ghost.gdshader")
## Length (m) of each straight piece of a line of sight (see aim_at_screen).
const SIGHT_PIECE := 1.5

## How far from the Imp (m, along the ground) he can put something.
@export var reach := 8.0
## He turns on the spot once it's this far (degrees) off where he faces, and
## keeps turning until it's in front, in shuffling half-steps: each lasts as
## long as his peg feet's turn_step patter (or `step_time` seconds without the
## clip), turning him at most `step_angle` degrees, eased round while his
## foot is up.
@export var turn_after := 35.0
@export var step_angle := 45.0
@export var step_time := 0.33
## The ghost glides to each new tile rather than jumping (per second).
@export var glide := 22.0
## How fast the left stick slides it (m/s along the ground).
@export var stick_speed := 6.0
## The ghost's see-through purple (alpha = how see-through).
@export var ghost_tint := Color(0.58, 0.16, 1.0, 0.55)
## Follow the real mouse (off for tests, which aim it themselves).
@export var follow_mouse := true
## Setting it down: it thunks down squashed this much (over `land_thunk`
## seconds) and springs back up with a wobble over `land_time`.
@export var land_squash := 0.22
@export var land_thunk := 0.07
@export var land_time := 0.5

## The kind being placed, or "".
var placing := ""
var _confirm_requested := false
## Whether it can go where it is now.
var valid := false
## The tile it's over, and where it would stand (the middle of its base).
var cell := Vector2i.ZERO
var target := Vector3.ZERO
## The point aimed at, before snapping to its tile.
var _aim := Vector3.ZERO
## Quarter turns (WorldObjects' rotation; always 0 for now).
var turns := 0
var ghost: Node3D
var cursor_hidden := false
## Placing a structure from the map overlook (see the class notes).
var overlook := false
var _camera: IsoCamera
var _was_visible := true
## Villagers that are all that stand in the way of the spot (it would fit
## without them).
var in_the_way: Array[CharacterMotor] = []
## Parts of him drawn on their own (top_level: his smoke hair), hidden too.
var _hidden_parts: Array[Node3D] = []
var _footprint := AABB()
var _fit_query: PhysicsShapeQueryParameters3D
var _fit_offset := Vector3.ZERO
var _ghost_mat: ShaderMaterial
var _player: CharacterMotor
var _was_frozen := false
var _turning := false
## Steps taken this placement (for tests and tuning).
var steps_taken := 0
var _step_left := 0.0
var _step_length := 0.0
var _step_from := 0.0
var _step_turn := 0.0
@onready var _modes := get_node(^"/root/InputMode")


func _ready() -> void:
	add_to_group("entity_placer")
	process_mode = Node.PROCESS_MODE_ALWAYS  # to show the cursor while paused


func is_placing() -> bool:
	return placing != ""


func _grid() -> WorldGrid:
	return get_tree().get_first_node_in_group("world_grid") as WorldGrid


## The IDs of everything placed of a kind the placer can pick up.
func placed_ids() -> Array[String]:
	var out: Array[String] = []
	var grid := _grid()
	if grid:
		for id: String in grid.objects.ids():
			if WorldObjects.scenes.has(grid.objects.kind_of(id)):
				out.append(id)
	return out


## Remove all of them (the debug menu's clear).
func clear_placed() -> void:
	var grid := _grid()
	for id in placed_ids():
		grid.objects.remove(id)


## Start placing a `kind` of world object. Refused while already placing, for
## kinds without a scene, or while the Imp is busy (frozen, limp, getting up).
func begin(kind: String) -> bool:
	var grid := _grid()
	if is_placing() or not WorldObjects.scenes.has(kind) or grid == null:
		return false
	_player = get_tree().get_first_node_in_group("player") as CharacterMotor
	if _player == null or _player.frozen or (_player.ragdoll and (_player.ragdoll.limp or _player.ragdoll.rising)):
		return false
	_camera = _player.get_viewport().get_camera_3d() as IsoCamera
	if _camera and _camera.showing_map():
		return false
	placing = kind
	turns = 0
	overlook = kind in WorldObjects.STRUCTURES
	_build_ghost(load(WorldObjects.scenes[kind]) as PackedScene)
	_was_frozen = _player.frozen
	_player.frozen = true
	_player.velocity = Vector3(0.0, _player.velocity.y, 0.0)  # frozen on the spot
	_turning = false
	_step_left = 0.0
	steps_taken = 0
	var ahead := 2.0
	if overlook:
		ahead = 4.0
		_was_visible = _player.visible
		_player.visible = false
		_hidden_parts.clear()
		for n in _player.find_children("*", "Node3D", true, false):
			var part := n as Node3D
			if part.top_level and part.visible:
				part.visible = false
				_hidden_parts.append(part)
		if _camera:
			var a := grid.cell_to_world(Vector2i.ZERO)
			var b := grid.cell_to_world(Vector2i(grid.width - 1, grid.depth - 1))
			_camera.set_overlook(true, _player.global_position, Rect2(Vector2(a.x, a.z), Vector2(b.x - a.x, b.z - a.z)))
	# Start in front of him until the cursor says otherwise.
	aim_at_world(_player.global_position + Basis(Vector3.UP, _player.facing_yaw) * Vector3.FORWARD * ahead)
	ghost.global_position = target
	_set_cursor_hidden(true)
	placement_started.emit(kind)
	return true


## Place it where it is, for good. Returns its object ID, or "" if it can't
## go there (and keeps placing).
func confirm() -> String:
	if is_placing() and not valid and overlook and not in_the_way.is_empty():
		_shoo()
		return ""
	if not is_placing() or not valid:
		return ""
	var grid := _grid()
	var objects := grid.objects
	var id := objects.place(grid, placing, cell, turns)
	if id == "":
		return ""
	var body := objects.body(id)
	if body:
		if body.has_method("land"):
			body.call("land")
		else:
			_land(body)
	var visual := _player.visual if _player and not overlook else null
	if overlook:
		_step_aside(objects.footprint(placing, cell, turns))
	_finish()
	if visual:
		visual.motion_event(&"release")
	placed.emit(id, body)
	return id


## Let it go: nothing is placed.
func cancel() -> void:
	if not is_placing():
		return
	_finish()
	cancelled.emit()


func _finish() -> void:
	_confirm_requested = false
	if ghost:
		ghost.queue_free()
		ghost = null
	if overlook:
		if _camera:
			_camera.set_overlook(false)
		if is_instance_valid(_player):
			_player.visible = _was_visible
		for part in _hidden_parts:
			if is_instance_valid(part):
				part.visible = true
		_hidden_parts.clear()
	overlook = false
	_camera = null
	_fit_query = null
	if is_instance_valid(_player):
		_player.frozen = _was_frozen
		if _player.visual:
			_player.visual.channel_target = null
	_turning = false
	_step_left = 0.0
	placing = ""
	valid = false
	_set_cursor_hidden(false)


func _set_cursor_hidden(hide: bool) -> void:
	cursor_hidden = hide
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN if hide else Input.MOUSE_MODE_VISIBLE


## The ghost: the entity's meshes alone (no collision, no scripts), drawn see-through.
func _build_ghost(scene: PackedScene) -> void:
	var source := scene.instantiate() as Node3D
	ghost = Node3D.new()
	ghost.name = "Ghost"
	var inset := WorldObjects.INSETS.has(placing)
	_ghost_mat = ShaderMaterial.new()
	_ghost_mat.shader = GHOST_SHADER
	_ghost_mat.set_shader_parameter("tint", ghost_tint)
	_footprint = AABB()
	var first := true
	for mi: MeshInstance3D in source.find_children("*", "MeshInstance3D", true, false):
		if mi.get_meta("no_ghost", false):
			continue
		var at := _relative_transform(source, mi)
		var copy := MeshInstance3D.new()
		copy.mesh = mi.mesh
		copy.transform = at
		copy.material_override = _ghost_mat
		copy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		copy.set_meta("no_curve", true)  # the ghost shader bends itself
		copy.extra_cull_margin = WorldCurve.EXTRA_CULL_MARGIN
		ghost.add_child(copy)
		var box := at * mi.get_aabb()
		_footprint = box if first else _footprint.merge(box)
		first = false
	source.free()
	var size := _footprint.size
	size.y = maxf(size.y, 1.0)
	var shape := BoxShape3D.new()
	shape.size = (size - Vector3(0.08, 0.08, 0.08)).max(Vector3(0.05, 0.05, 0.05))
	_fit_query = PhysicsShapeQueryParameters3D.new()
	_fit_query.shape = shape
	_fit_offset = Vector3(_footprint.get_center().x, size.y * 0.5 + 0.02, _footprint.get_center().z)
	# Edges round the whole footprint (the ghost has no rotation or scale, so
	# each mesh's own space is the ghost's, offset by its position).
	var mesh_at: Vector3 = (ghost.get_child(0) as Node3D).position if ghost.get_child_count() > 0 else Vector3.ZERO
	if inset:
		# A line round where it meets the ground and round its floor instead.
		_ghost_mat.set_shader_parameter("ground_rim", 1.0)
		_ghost_mat.set_shader_parameter("rim_floor", _footprint.position.y - mesh_at.y)
	else:
		_ghost_mat.set_shader_parameter("box_centre", _footprint.get_center() - mesh_at)
		_ghost_mat.set_shader_parameter("box_half", _footprint.size * 0.5)
	add_child(ghost)


static func _relative_transform(root: Node3D, node: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = node
	while n and n != root:
		t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


## Only fresh presses that reach the world count. Polling the global actions
## here would also see the press the picker consumed to start placement.
func _unhandled_input(event: InputEvent) -> void:
	if not is_placing() or get_tree().paused:
		return
	if event.is_action_pressed(&"place_confirm"):
		_confirm_requested = true  # aim at this frame's cursor before confirming
	elif event.is_action_pressed(&"place_cancel"):
		cancel()
	else:
		return
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not is_placing():
		return
	if get_tree().paused:
		if cursor_hidden:
			_set_cursor_hidden(false)  # the debug menu needs it
		return
	if not cursor_hidden:
		_set_cursor_hidden(true)
	if not is_instance_valid(_player) or (_player.ragdoll and _player.ragdoll.limp):
		cancel()
		return
	var vp := _player.get_viewport()
	var cam := vp.get_camera_3d() as IsoCamera
	var aimed := false
	if cam and _modes.pad:
		aimed = aim_at_screen(cam, vp.get_visible_rect().get_center()) if overlook else _aim_by_stick(cam, delta)
	elif cam and follow_mouse and DisplayServer.get_name() != "headless":
		aimed = aim_at_screen(cam, vp.get_mouse_position())
	if not aimed:
		valid = _fits(_grid())  # things move: shooed villagers clear off, others wander in
	ghost.global_position = ghost.global_position.lerp(target, 1.0 - exp(-glide * delta))
	_ghost_mat.set_shader_parameter("invalid", 0.0 if valid else 1.0)
	if not overlook:
		_channel(delta)
	if _confirm_requested:
		_confirm_requested = false
		confirm()


## The Imp holds it with his powers, turning on the spot to keep it in
## front: half a step at a time, his body coming round while his foot is up.
func _channel(delta: float) -> void:
	var centre := ghost.global_position + Vector3.UP * _footprint.get_center().y
	var v := _player.visual
	if v:
		v.channel_target = centre
	if _step_left > 0.0:
		_step_left = maxf(_step_left - delta, 0.0)
		var t := 1.0 - _step_left / _step_length
		_player.facing_yaw = _step_from + _step_turn * smoothstep(0.0, 1.0, t)
		if _step_left > 0.0:
			return
	var to := centre - _player.global_position
	if Vector2(to.x, to.z).length() < 0.2:
		return
	var err := angle_difference(_player.facing_yaw, atan2(-to.x, -to.z))
	if absf(err) > deg_to_rad(turn_after):
		_turning = true
	elif absf(err) < deg_to_rad(4.0):
		_turning = false
	if not _turning:
		return
	# The next half-step.
	_step_from = _player.facing_yaw
	_step_turn = clampf(err, -deg_to_rad(step_angle), deg_to_rad(step_angle))
	_step_length = step_time
	if v and v.has_method("clip_length") and v.clip_length(&"turn_step") > 0.0:
		_step_length = v.clip_length(&"turn_step")
	_step_left = _step_length
	steps_taken += 1


## Aim at whatever is drawn under screen point `at` of camera `cam`; false if
## that's nothing. The line of sight bends the other way to the drawn globe
## through the flat world, so it's followed in short straight pieces.
func aim_at_screen(cam: IsoCamera, at: Vector2) -> bool:
	var pieces := ceili((cam.far - cam.near) / SIGHT_PIECE)
	var from := cam.unbend(cam.project_position(at, cam.near))
	for i in pieces:
		var to := cam.unbend(cam.project_position(at, cam.near + (i + 1) * SIGHT_PIECE))
		var hit := _ray(from, to)
		if hit:
			aim_at_world(hit.position, hit.normal)
			return true
		from = to
	return false


## The left stick slides the aim over the ground, along the screen, up and
## down cliffs alike; false if it's at rest. It stays in his reach and wholly
## on the screen, sliding along the edge when only part of the way is open.
func _aim_by_stick(cam: IsoCamera, delta: float) -> bool:
	var stick := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if stick.is_zero_approx():
		_aim = target  # the next nudge starts from the middle of its tile
		return false
	var turned := Basis(Vector3.UP, cam.global_rotation.y)
	var across := turned.x * stick.x
	var along := turned.z * stick.y
	for way: Vector3 in [across + along, across, along]:
		var next := _aim + way * stick_speed * delta
		if _stick_can_reach(cam, next):
			aim_at_world(next)
			return true
	return false


func _stick_can_reach(cam: IsoCamera, point: Vector3) -> bool:
	if _from_him(point) < _from_him(_aim):
		return true  # always back toward him, wherever the mouse had left it
	var grid := _grid()
	var middle := grid.cell_to_world(grid.world_to_cell(point))
	if _from_him(middle) > reach:
		return false
	var screen := cam.get_viewport().get_visible_rect()
	for i in 8:
		if not screen.has_point(cam.unproject_position(cam.bend(middle + _footprint.get_endpoint(i)))):
			return false
	return true


## How far `point` is from the Imp along the ground.
func _from_him(point: Vector3) -> float:
	return Vector2(point.x - _player.global_position.x, point.z - _player.global_position.z).length()


## Aim at a world point (on a surface with `normal`): the tile it's on, or,
## pointing at the side of something, the tile beside it.
func aim_at_world(point: Vector3, normal := Vector3.UP) -> void:
	var grid := _grid()
	var side := Vector3(normal.x, 0.0, normal.z)
	if side.length() > 0.7:
		point += side.normalized() * 0.5 * WorldGrid.TILE_SIZE
	_aim = point
	cell = grid.world_to_cell(point)
	target = grid.objects.footprint_center_world(grid, placing, cell, turns)
	valid = _fits(grid)


## Whether it can go at `cell`: somewhere the world takes it, in his reach,
## and clear of everyone.
func _fits(grid: WorldGrid) -> bool:
	in_the_way.clear()
	if not grid.objects.can_place(grid, placing, cell, turns):
		return false
	if _from_him(target) > reach and not overlook:
		return false
	# Clear of everyone (from the overlook, the hidden Imp steps aside instead).
	_fit_query.transform = Transform3D(Basis(), target + _fit_offset)
	var blocked := false
	for hit in get_world_3d().direct_space_state.intersect_shape(_fit_query, 8):
		if overlook and (hit.collider == _player or (hit.collider is PhysicalBone3D and _player.is_ancestor_of(hit.collider))):
			continue
		if hit.collider is CharacterMotor and hit.collider != _player:
			if not in_the_way.has(hit.collider):
				in_the_way.append(hit.collider)
			blocked = true
		elif hit.collider is CharacterBody3D or hit.collider is PhysicalBone3D:
			in_the_way.clear()
			return false
	return not blocked


## Everyone standing on the building site jumps and scurries off.
func _shoo() -> void:
	var area := _grid().objects.footprint(placing, cell, turns)
	var went: Array = []
	for villager in in_the_way:
		for child in villager.get_children():
			if child is VillagerBrain and (child as VillagerBrain).scurry(area):
				went.append(villager)
	if not went.is_empty():
		shooed.emit(went)


## A structure set down over the (hidden) Imp: he steps out to the nearest
## open tile beside it, so he isn't left inside it.
func _step_aside(area: Rect2i) -> void:
	var grid := _grid()
	var at := grid.world_to_cell(_player.global_position)
	var clear := area.grow(1)
	if not clear.has_point(at):
		return
	var at_level := grid.get_level(at)
	var best := Vector2i(-1, -1)
	var best_d := INF
	var around := area.grow(3)
	for x in range(around.position.x, around.end.x):
		for z in range(around.position.y, around.end.y):
			var c := Vector2i(x, z)
			if clear.has_point(c) or not grid.in_bounds(c) or not grid.is_walkable(c) or grid.get_level(c) != at_level:
				continue
			var d := Vector2(c - at).length()
			if d < best_d:
				best_d = d
				best = c
	if best.x >= 0:
		_player.global_position = grid.cell_to_world(best)
		_player.reset_physics_interpolation()


## A ray that passes through characters, and the grid's invisible barriers.
func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, to)
	var skip: Array[RID] = [_grid().barrier_rid()]
	for i in 6:
		query.exclude = skip
		var hit := space.intersect_ray(query)
		if hit.is_empty() or not (hit.collider is CharacterBody3D or hit.collider is PhysicalBone3D):
			return hit
		skip.append(hit.rid)
	return {}


## Set down with a thunk: each direct child (its meshes' pivot at the base)
## squashes flat, then springs back up with a wobble.
func _land(entity: Node3D) -> void:
	for part in entity.get_children():
		if not part is Node3D or part is CollisionShape3D:
			continue
		var node := part as Node3D
		var rest := node.scale
		var squat := rest * Vector3(1.0 + land_squash * 0.5, 1.0 - land_squash, 1.0 + land_squash * 0.5)
		node.scale = rest * Vector3(0.95, 1.08, 0.95)  # still a touch stretched from the drop
		var t := node.create_tween()
		t.tween_property(node, "scale", squat, land_thunk).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_property(node, "scale", rest, land_time).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## For the debug readout.
func describe() -> String:
	var count := placed_ids().size()
	if not is_placing():
		return "%d placed" % count
	return "placing %s at %s %s%s, %d placed" % [placing, cell, "(fits)" if valid else "(can't go there)", " from the overlook" if overlook else "", count]
