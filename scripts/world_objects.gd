@tool
class_name WorldObjects
extends RefCounted
## One record per object. The reverse tile index and physical bodies are
## derived, so neither can become a second source of truth in a save.

## Scenery plus the placeable items registered below. Only items can be stashed.
static var _sizes := {"block": Vector2i.ONE, "bench": Vector2i(2, 1), "test_pond": Vector2i(3, 2)}
static var scenes := {"test_pond": "res://scenes/props/test_pond.tscn"}
static var _items_by_kind: Dictionary[String, StringName] = {}
## Structures: placed from the map overlook rather than by the Imp's powers.
const STRUCTURES := ["test_pond"]
## Kinds sunk into the ground: the terrain leaves an oval hole for each,
## inset this far (m) from the edge of its footprint; the scene fills it.
const INSETS := {"test_pond": 0.2}
## Points round each inset's oval (the terrain's hole and the scene's banks
## share them, so they meet without a gap).
const INSET_SEGMENTS := 48
const BUILDABLE_KINDS := [WorldGrid.Kind.GRASS, WorldGrid.Kind.SAND, WorldGrid.Kind.PATH]
var _objects := {}
var _cells := {}
var _bodies := {}
var _next := 1
var reserved := {}  # fixed scenery and spawn points, rebuilt from the scene


static func _static_init() -> void:
	for id: StringName in ItemRegistry.ids():
		var item := ItemRegistry.get_def(id)
		if not item.has("world_kind"):
			continue
		var kind: String = item.world_kind
		assert(not kind.is_empty() and not _sizes.has(kind), "Duplicate or empty world kind: " + kind)
		_items_by_kind[kind] = id
		_sizes[kind] = item.footprint
		scenes[kind] = item.scene
	scenes.make_read_only()


## The registry ID for a saved world kind, empty for scenery and structures.
static func item_id_for_kind(kind: String) -> StringName:
	return _items_by_kind.get(kind, &"")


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


## The box round everything drawn of `what`, in the world.
static func bounds(what: Node3D) -> AABB:
	var all := AABB(what.global_position, Vector3.ZERO)
	for m: MeshInstance3D in what.find_children("*", "MeshInstance3D", true, false):
		all = all.merge(m.global_transform * m.get_aabb())
	return all


## The nearest large item with a side within `reach` (metres) of someone
## standing at `feet`, on their own level ("" if there's none).
func nearest_large(feet: Vector3, reach: float) -> String:
	var best := ""
	for id: String in _objects:
		if not _items_by_kind.has(_objects[id].kind) or not _bodies.has(id):
			continue
		var box := bounds(_bodies[id])
		if absf(box.position.y - feet.y) > 0.3:
			continue
		var gap := Vector2(feet.x, feet.z).distance_to(Vector2(clampf(feet.x, box.position.x, box.end.x), clampf(feet.z, box.position.z, box.end.z)))
		if gap <= reach:
			best = id
			reach = gap
	return best


## Oval radii (XZ, metres) for an inset kind, shared by terrain holes and scenes.
static func inset_radii(kind: String, turns := 0) -> Vector2:
	var size: Vector2i = _sizes.get(kind, Vector2i.ZERO)
	if turns % 2 != 0:
		size = Vector2i(size.y, size.x)
	return Vector2(size) * WorldGrid.TILE_SIZE * 0.5 - Vector2.ONE * float(INSETS.get(kind, 0.0))


## World-space centre of an object's footprint on `grid`.
func footprint_center_world(grid: WorldGrid, kind: String, origin: Vector2i, turns: int) -> Vector3:
	var rect := footprint(kind, origin, turns)
	return (grid.cell_to_world(origin) + grid.cell_to_world(rect.end - Vector2i.ONE)) * 0.5


## The oval holes the terrain leaves for inset kinds, in the grid's own
## space: [{rect: Rect2 (XZ, the footprint), centre: Vector2, radii: Vector2,
## height: float (ground level)}].
func insets(grid: WorldGrid) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in _objects:
		var rec: Dictionary = _objects[id]
		if not INSETS.has(rec.kind):
			continue
		var origin := Vector2i(rec.x, rec.z)
		var rect := footprint(rec.kind, origin, rec.turns)
		var a := grid.to_local(grid.cell_to_world(origin)) - Vector3(0.5, 0.0, 0.5) * WorldGrid.TILE_SIZE
		var area := Rect2(Vector2(a.x, a.z), Vector2(rect.size) * WorldGrid.TILE_SIZE)
		out.append({
			"rect": area,
			"centre": area.get_center(),
			"radii": inset_radii(rec.kind, rec.turns),
			"height": grid.get_level(origin) * grid.level_height,
		})
	return out


## Whether a cell is under an inset (its terrain top has a hole in it).
func is_inset(cell: Vector2i) -> bool:
	var id := id_at(cell)
	return id != "" and INSETS.has(_objects[id].kind)


func footprint(kind: String, origin: Vector2i, turns: int) -> Rect2i:
	var size: Vector2i = _sizes.get(kind, Vector2i.ZERO)
	return Rect2i(origin, size if turns % 2 == 0 else Vector2i(size.y, size.x))


func can_place(grid: WorldGrid, kind: String, origin: Vector2i, turns := 0, moving := "") -> bool:
	if not _sizes.has(kind) or not grid.in_bounds(origin):
		return false
	var rect := footprint(kind, origin, turns)
	var origin_level := grid.get_level(origin)
	for x in range(origin.x, rect.end.x):
		for z in range(origin.y, rect.end.y):
			var cell := Vector2i(x, z)
			if not grid.in_bounds(cell) or reserved.has(cell) or grid.has_tree(cell):
				return false
			var existing := id_at(cell)
			if existing != "" and existing != moving:
				return false
			if grid.get_level(cell) != origin_level or grid.get_kind(cell) not in BUILDABLE_KINDS:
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
		var grid := _bodies[id].get_parent() as WorldGrid
		if grid and INSETS.has(rec.kind):
			grid.queue_rebuild()  # fill its hole back in
		if _bodies[id].is_inside_tree():
			Item.wake(_bodies[id].get_tree(), bounds(_bodies[id]).grow(0.1))  # anything lying on it falls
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
	var middle := grid.to_local(footprint_center_world(grid, rec.kind, origin, rec.turns))
	if scenes.has(rec.kind):
		var made := (load(scenes[rec.kind]) as PackedScene).instantiate() as Node3D
		made.name = id
		made.rotation.y = rec.turns * PI / 2.0
		made.position = middle
		grid.add_child(made)
		_bodies[id] = made
		if INSETS.has(rec.kind):
			grid.queue_rebuild()  # cut its hole
		return
	var body := StaticBody3D.new()
	body.name = id
	var height := 0.48 if rec.kind == "bench" else 0.9
	var size := Vector3(_sizes[rec.kind].x - 0.08, height, _sizes[rec.kind].y - 0.08)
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
