class_name EntityPlacer
extends Node3D
## The entity placement suite (proposal, awaiting owner review): how the Imp
## puts things into the world. `begin(kind)` picks up a kind of world object
## (one of WorldObjects.SCENES) as a see-through purple ghost that takes the
## mouse cursor's place: the cursor hides and the ghost follows whatever is
## under it, snapped to its tile (pointing at the side of something puts it in
## the tile beside). It tints red where it can't go: out of the Imp's reach,
## somewhere WorldObjects won't take it (taken, reserved, a tree, uneven or
## unsuitable ground), or where a character stands. Meanwhile the Imp is
## frozen in place, moving it with his powers: arms held out toward it,
## trembling, eyes on it, turning on the spot to keep it in front of him (see
## GlbCharacterVisual's channel). Confirm (`place_confirm`) and it's placed
## for good through the grid's WorldObjects (saved with the world), landing
## solid with a thunk; cancel (`place_cancel`) to let it go.

signal placement_started(kind: String)
signal placed(id: String, body: Node3D)
signal cancelled

const GHOST_SHADER := preload("res://shaders/placement_ghost.gdshader")

## How far from the Imp (m, along the ground) he can put something.
@export var reach := 8.0
## He turns on the spot once it's this far (degrees) off where he faces, and
## keeps turning until it's in front, in shuffling half-steps: each one his
## peg feet's little turn_step patter (or `step_time` seconds without the
## clip), turning him at most `step_angle` degrees, eased round while his
## foot is up.
@export var turn_after := 35.0
@export var step_angle := 45.0
@export var step_time := 0.33
## The ghost glides to each new tile rather than jumping (per second).
@export var glide := 22.0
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
## Whether it can go where it is now.
var valid := false
## The tile it's over, and where it would stand (the middle of its base).
var cell := Vector2i.ZERO
var target := Vector3.ZERO
## Quarter turns (WorldObjects' rotation; always 0 for now).
var turns := 0
var ghost: Node3D
var cursor_hidden := false
var _footprint := AABB()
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
			if WorldObjects.SCENES.has(grid.objects.kind_of(id)):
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
	if is_placing() or not WorldObjects.SCENES.has(kind) or _grid() == null:
		return false
	_player = get_tree().get_first_node_in_group("player") as CharacterMotor
	if _player == null or _player.frozen or (_player.ragdoll and (_player.ragdoll.limp or _player.ragdoll.rising)):
		return false
	placing = kind
	turns = 0
	_build_ghost(load(WorldObjects.SCENES[kind]) as PackedScene)
	_was_frozen = _player.frozen
	_player.frozen = true
	_player.velocity = Vector3(0.0, _player.velocity.y, 0.0)  # frozen on the spot
	_turning = false
	_step_left = 0.0
	steps_taken = 0
	# Start in front of him until the cursor says otherwise.
	aim_at_world(_player.global_position + Basis(Vector3.UP, _player.facing_yaw) * Vector3.FORWARD * 2.0)
	ghost.global_position = target
	_set_cursor_hidden(true)
	placement_started.emit(kind)
	return true


## Place it where it is, for good. Returns its object ID, or "" if it can't
## go there (and keeps placing).
func confirm() -> String:
	if not is_placing() or not valid:
		return ""
	var objects := _grid().objects
	var id := objects.place(_grid(), placing, cell, turns)
	if id == "":
		return ""
	var body := objects.body(id)
	if body:
		_land(body)
	var visual := _player.visual if _player else null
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
	if ghost:
		ghost.queue_free()
		ghost = null
	if _player:
		_player.frozen = _was_frozen
		if _player.visual:
			_player.visual.channel_target = null
			if _turning or _step_left > 0.0:
				_player.visual.motion_event(&"turn_done")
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
	_ghost_mat = ShaderMaterial.new()
	_ghost_mat.shader = GHOST_SHADER
	_ghost_mat.set_shader_parameter("tint", ghost_tint)
	_footprint = AABB()
	var first := true
	for mi: MeshInstance3D in source.find_children("*", "MeshInstance3D", true, false):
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
	# Edges round the whole footprint (the ghost has no rotation or scale, so
	# each mesh's own space is the ghost's, offset by its position).
	var mesh_at: Vector3 = (ghost.get_child(0) as Node3D).position if ghost.get_child_count() > 0 else Vector3.ZERO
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
	if follow_mouse and DisplayServer.get_name() != "headless":
		var cam := _player.get_viewport().get_camera_3d()
		if cam:
			aim_at_screen(cam, _player.get_viewport().get_mouse_position())
	ghost.global_position = ghost.global_position.lerp(target, 1.0 - exp(-glide * delta))
	_ghost_mat.set_shader_parameter("invalid", 0.0 if valid else 1.0)
	_channel(delta)
	if Input.is_action_just_pressed("place_confirm"):
		confirm()
	elif Input.is_action_just_pressed("place_cancel"):
		cancel()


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
		if _turning and v:
			v.motion_event(&"turn_done")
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
	if v:
		v.motion_event(&"turn_step", absf(_step_turn) / PI)  # small: a patter, no hop


## Aim at whatever is under screen point `at` of camera `cam`.
func aim_at_screen(cam: Camera3D, at: Vector2) -> void:
	var from := cam.project_ray_origin(at)
	var dir := cam.project_ray_normal(at)
	var hit := _ray(from, from + dir * 200.0)
	if hit:
		aim_at_world(hit.position, hit.normal)
		return
	var ground = Plane(Vector3.UP, _player.global_position.y).intersects_ray(from, dir)
	if ground != null:
		aim_at_world(ground)


## Aim at a world point (on a surface with `normal`): the tile it's on, or,
## pointing at the side of something, the tile beside it.
func aim_at_world(point: Vector3, normal := Vector3.UP) -> void:
	var grid := _grid()
	var side := Vector3(normal.x, 0.0, normal.z)
	if side.length() > 0.7:
		point += side.normalized() * 0.5 * WorldGrid.TILE_SIZE
	cell = grid.world_to_cell(point)
	var rect := grid.objects.footprint(placing, cell, turns)
	target = (grid.cell_to_world(cell) + grid.cell_to_world(rect.end - Vector2i.ONE)) * 0.5
	valid = _fits(grid)


## Whether it can go at `cell`: somewhere the world takes it, in his reach,
## and clear of everyone.
func _fits(grid: WorldGrid) -> bool:
	if not grid.objects.can_place(grid, placing, cell, turns):
		return false
	var flat := Vector2(target.x - _player.global_position.x, target.z - _player.global_position.z)
	if flat.length() > reach:
		return false
	var shape := BoxShape3D.new()
	shape.size = (_footprint.size - Vector3(0.08, 0.08, 0.08)).max(Vector3(0.05, 0.05, 0.05))
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis(), target + _footprint.get_center() + Vector3.UP * 0.02)
	for hit in get_world_3d().direct_space_state.intersect_shape(query, 8):
		if hit.collider is CharacterBody3D or hit.collider is PhysicalBone3D:
			return false
	return true


## A ray that passes through characters.
func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, to)
	var skip: Array[RID] = []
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
	return "placing %s at %s %s, %d placed" % [placing, cell, "(fits)" if valid else "(can't go there)", count]
