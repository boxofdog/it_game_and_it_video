@tool
class_name WorldObjects
extends RefCounted
## One record per object. The reverse tile index and physical bodies are
## derived, so neither can become a second source of truth in a save.

const SIZES := {"block": Vector2i.ONE, "bench": Vector2i(2, 1), "test_cube": Vector2i.ONE}
## Kinds drawn from a scene (origin at the middle of its base) rather than a
## placeholder box; these are the ones EntityPlacer can pick up.
const SCENES := {"test_cube": "res://scenes/props/test_cube.tscn"}
var _objects := {}
var _cells := {}
var _bodies := {}
var _next := 1
var reserved := {}  # fixed scenery and spawn points, rebuilt from the scene


func id_at(cell: Vector2i) -> String:
	return _cells.get(cell, "")


func at(cell: Vector2i) -> Dictionary:
	return _objects.get(id_at(cell), {}).duplicate()


## Every object's ID.
func ids() -> Array:
	return _objects.keys()


## An object's kind ("" if there's no such object).
func kind_of(id: String) -> String:
	return _objects.get(id, {}).get("kind", "")


## The body spawned for an object (null if there's none).
func body(id: String) -> Node3D:
	return _bodies.get(id)


func footprint(kind: String, origin: Vector2i, turns: int) -> Rect2i:
	var size: Vector2i = SIZES.get(kind, Vector2i.ZERO)
	return Rect2i(origin, size if turns % 2 == 0 else Vector2i(size.y, size.x))


func can_place(grid: WorldGrid, kind: String, origin: Vector2i, turns := 0, moving := "") -> bool:
	if not SIZES.has(kind) or not grid.in_bounds(origin):
		return false
	var rect := footprint(kind, origin, turns)
	for x in range(origin.x, rect.end.x):
		for z in range(origin.y, rect.end.y):
			var cell := Vector2i(x, z)
			if not grid.in_bounds(cell) or reserved.has(cell) or grid.has_tree(cell):
				return false
			if id_at(cell) != "" and id_at(cell) != moving:
				return false
			if grid.get_level(cell) != grid.get_level(origin) or grid.get_kind(cell) not in [WorldGrid.Kind.GRASS, WorldGrid.Kind.SAND, WorldGrid.Kind.PATH]:
				return false
	return true


func place(grid: WorldGrid, kind: String, origin: Vector2i, turns := 0) -> String:
	if not can_place(grid, kind, origin, turns):
		return ""
	var id := "object_%d" % _next
	_next += 1
	_register(id, kind, origin, posmod(turns, 4))
	_spawn(grid, id)
	return id


func move(grid: WorldGrid, id: String, origin: Vector2i, turns: int) -> bool:
	if not _objects.has(id):
		return false
	var kind: String = _objects[id].kind
	if not can_place(grid, kind, origin, turns, id):
		return false
	remove(id)
	_register(id, kind, origin, posmod(turns, 4))
	_spawn(grid, id)
	return true


func remove(id: String) -> bool:
	if not _objects.has(id):
		return false
	var rec: Dictionary = _objects[id]
	var rect := footprint(rec.kind, Vector2i(rec.x, rec.z), rec.turns)
	for x in range(rect.position.x, rect.end.x):
		for z in range(rect.position.y, rect.end.y):
			_cells.erase(Vector2i(x, z))
	_objects.erase(id)
	if _bodies.has(id):
		_bodies[id].free()
		_bodies.erase(id)
	return true


func _register(id: String, kind: String, origin: Vector2i, turns: int) -> void:
	_objects[id] = {"kind": kind, "x": origin.x, "z": origin.y, "turns": turns}
	var rect := footprint(kind, origin, turns)
	for x in range(origin.x, rect.end.x):
		for z in range(origin.y, rect.end.y):
			_cells[Vector2i(x, z)] = id


func _spawn(grid: WorldGrid, id: String) -> void:
	var rec: Dictionary = _objects[id]
	var origin := Vector2i(rec.x, rec.z)
	var rect := footprint(rec.kind, origin, rec.turns)
	var middle := grid.to_local((grid.cell_to_world(origin) + grid.cell_to_world(rect.end - Vector2i.ONE)) * 0.5)
	if SCENES.has(rec.kind):
		var made := (load(SCENES[rec.kind]) as PackedScene).instantiate() as Node3D
		made.name = id
		made.rotation.y = rec.turns * PI / 2.0
		made.position = middle
		grid.add_child(made)
		_bodies[id] = made
		return
	var body := StaticBody3D.new()
	body.name = id
	var height := 0.48 if rec.kind == "bench" else 0.9
	var size := Vector3(SIZES[rec.kind].x - 0.08, height, SIZES[rec.kind].y - 0.08)
	var box := BoxShape3D.new()
	box.size = size
	var collision := CollisionShape3D.new()
	collision.shape = box
	body.add_child(collision)
	var mesh := BoxMesh.new()
	mesh.material = StandardMaterial3D.new()
	mesh.size = size
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	body.add_child(visual)
	body.rotation.y = rec.turns * PI / 2.0
	body.position = middle + Vector3.UP * height * 0.5
	grid.add_child(body)
	_bodies[id] = body


func clear() -> void:
	for id in _objects.keys():
		remove(id)


func spawn_all(grid: WorldGrid) -> void:
	for id in _objects:
		_spawn(grid, id)


func to_dict() -> Dictionary:
	return {"next": _next, "records": _objects.duplicate(true)}


## Decode into a fresh index before replacing anything in the live scene.
func read_records(grid: WorldGrid, data: Variant) -> bool:
	if not data is Dictionary or not data.get("records") is Dictionary or not WorldSnapshot.integer(data.get("next"), 1, 2147483647):
		return false
	_next = int(data.next)
	for id in data.records:
		if not id is String or not id.begins_with("object_"):
			return false
		var serial := int(id.trim_prefix("object_"))
		if serial < 1 or serial >= _next or id != "object_%d" % serial:
			return false
		var r: Variant = data.records[id]
		if not r is Dictionary or not r.get("kind") is String or not WorldSnapshot.integer(r.get("turns"), 0, 3):
			return false
		if not WorldSnapshot.integer(r.get("x"), 0, grid.width - 1) or not WorldSnapshot.integer(r.get("z"), 0, grid.depth - 1):
			return false
		var origin := Vector2i(int(r.x), int(r.z))
		if not can_place(grid, r.kind, origin, int(r.turns)):
			return false
		_register(id, r.kind, origin, int(r.turns))
	return true
