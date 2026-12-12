@tool
class_name WorldGrid
extends Node3D
## The tile-based world: a grid of 1 m tiles, each with a height level and a
## ground type, Animal Crossing style.
##
## The island is authored as two small images where 1 pixel = 1 tile
## (see assets/maps/README.md for the colour legend):
##   - height_map: which level each tile is on (0, 1, 2, 3) plus ramps
##   - ground_map: what's painted on top (path, sand, water), transparent = grass
##
## From those it builds the terrain mesh, cliff faces, water, and collision.
## Cliffs get invisible barriers so you can't walk off edges or into water;
## ramps are the only way between levels.
##
## Game code can change tiles at runtime (terraforming, placing a pond...):
##     grid.set_kind(cell, WorldGrid.Kind.WATER)
##     grid.set_level(cell, 1)
##     grid.rebuild()

signal rebuilt

enum Kind { GRASS, PATH, SAND, WATER, RAMP }
enum Dir { NORTH, EAST, SOUTH, WEST }  # North is -Z, i.e. "up" in the map image

const TILE_SIZE := 1.0
const DIR_OFFSETS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
const EPS := 0.001

## Map colour legends. The closest colour wins, so slightly-off colours still work.
const HEIGHT_LEGEND := {
	"level_0": Color8(60, 120, 48),
	"level_1": Color8(100, 160, 70),
	"level_2": Color8(140, 200, 100),
	"level_3": Color8(180, 240, 130),
	"ramp": Color8(255, 0, 255),
}
const GROUND_LEGEND := {
	Kind.PATH: Color8(200, 170, 120),
	Kind.SAND: Color8(240, 220, 150),
	Kind.WATER: Color8(32, 80, 160),
}

@export var height_map: Texture2D:
	set(value):
		height_map = value
		_queue_rebuild(true)
@export var ground_map: Texture2D:
	set(value):
		ground_map = value
		_queue_rebuild(true)

@export_group("Shape")
## How tall one level (one cliff) is, in metres.
@export var level_height: float = 1.25:
	set(value):
		level_height = value
		_queue_rebuild()
## How far below the surrounding ground the water surface sits.
@export var water_drop: float = 0.3:
	set(value):
		water_drop = value
		_queue_rebuild()
## How far the invisible cliff barriers reach above the top of a cliff.
@export var barrier_height: float = 3.0
## How many tiles of open ocean to draw around the island.
@export var ocean_margin: int = 24:
	set(value):
		ocean_margin = value
		_queue_rebuild()

@export_group("Look")
## Faint checkerboard on the ground so you can see the tiles. Handy while building.
@export var show_tile_checker: bool = true:
	set(value):
		show_tile_checker = value
		_queue_rebuild()
@export var grass_color := Color(0.45, 0.68, 0.35):
	set(value):
		grass_color = value
		_queue_rebuild()
@export var path_color := Color(0.80, 0.70, 0.52):
	set(value):
		path_color = value
		_queue_rebuild()
@export var sand_color := Color(0.93, 0.86, 0.62):
	set(value):
		sand_color = value
		_queue_rebuild()
@export var ramp_color := Color(0.66, 0.56, 0.45):
	set(value):
		ramp_color = value
		_queue_rebuild()
@export var cliff_color := Color(0.60, 0.48, 0.38):
	set(value):
		cliff_color = value
		_queue_rebuild()
@export var riverbed_color := Color(0.33, 0.40, 0.33):
	set(value):
		riverbed_color = value
		_queue_rebuild()
@export var water_material: Material

var width: int = 0
var depth: int = 0

var _level := PackedInt32Array()
var _kind := PackedByteArray()
var _ramp_dir := PackedByteArray()  # uphill direction (Dir)
var _ramp_idx := PackedByteArray()  # which tile of the ramp this is, from the bottom
var _ramp_len := PackedByteArray()  # how many tiles long the ramp is

var _mesh_instance: MeshInstance3D
var _body: StaticBody3D
var _collision: CollisionShape3D
var _terrain_material: StandardMaterial3D
var _rebuild_queued := false
var _reload_queued := false


func _ready() -> void:
	_ensure_nodes()
	load_from_maps()
	rebuild()


# --- Coordinates ------------------------------------------------------------

func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < depth


## World position of the centre of a tile, at its ground height.
func cell_to_world(cell: Vector2i) -> Vector3:
	var origin := _origin()
	var p := Vector3(origin.x + (cell.x + 0.5) * TILE_SIZE, 0.0, origin.y + (cell.y + 0.5) * TILE_SIZE)
	p.y = get_surface_height(cell)
	return global_transform * p


func world_to_cell(world_pos: Vector3) -> Vector2i:
	var p := global_transform.affine_inverse() * world_pos
	var origin := _origin()
	return Vector2i(floori((p.x - origin.x) / TILE_SIZE), floori((p.z - origin.y) / TILE_SIZE))


## The grid is centred on this node.
func _origin() -> Vector2:
	return Vector2(-width * TILE_SIZE * 0.5, -depth * TILE_SIZE * 0.5)


# --- Reading and editing tiles ----------------------------------------------

func get_level(cell: Vector2i) -> int:
	return _level[_i(cell)] if in_bounds(cell) else 0


func set_level(cell: Vector2i, level: int) -> void:
	if in_bounds(cell):
		_level[_i(cell)] = level


func get_kind(cell: Vector2i) -> Kind:
	return _kind[_i(cell)] as Kind if in_bounds(cell) else Kind.WATER


## Note: ramps are worked out from the height map; to add one at runtime,
## use set_ramp() instead.
func set_kind(cell: Vector2i, kind: Kind) -> void:
	if in_bounds(cell):
		_kind[_i(cell)] = kind


## Make a tile part of a ramp. `uphill` is the direction you walk to go up,
## `index` counts from the bottom tile (0) and `length` is the ramp's length in tiles.
func set_ramp(cell: Vector2i, base_level: int, uphill: Dir, index: int = 0, length: int = 1) -> void:
	if not in_bounds(cell):
		return
	var i := _i(cell)
	_kind[i] = Kind.RAMP
	_level[i] = base_level
	_ramp_dir[i] = uphill
	_ramp_idx[i] = index
	_ramp_len[i] = length


## Can the player (or a villager) stand on this tile?
func is_walkable(cell: Vector2i) -> bool:
	return in_bounds(cell) and get_kind(cell) != Kind.WATER


## Height of the ground at the centre of a tile (riverbed for water, middle of a ramp).
func get_surface_height(cell: Vector2i) -> float:
	var c := _corners(cell.x, cell.y)
	return (c[0] + c[1] + c[2] + c[3]) * 0.25


func _i(cell: Vector2i) -> int:
	return cell.y * width + cell.x


# --- Loading from the map images --------------------------------------------

func load_from_maps() -> void:
	if height_map == null:
		_resize(0, 0)
		return
	var himg := height_map.get_image()
	if himg.is_compressed():
		himg.decompress()
	_resize(himg.get_width(), himg.get_height())

	var gimg: Image = null
	if ground_map:
		gimg = ground_map.get_image()
		if gimg.is_compressed():
			gimg.decompress()
		if gimg.get_size() != himg.get_size():
			push_warning("WorldGrid: ground_map is %s but height_map is %s. They should match." % [gimg.get_size(), himg.get_size()])

	var ramp_cells: Array[Vector2i] = []
	for z in depth:
		for x in width:
			var cell := Vector2i(x, z)
			var key: String = _closest(himg.get_pixel(x, z), HEIGHT_LEGEND)
			if key == "ramp":
				ramp_cells.append(cell)
			else:
				_level[_i(cell)] = int(key.trim_prefix("level_"))
			if gimg and x < gimg.get_width() and z < gimg.get_height():
				var gp := gimg.get_pixel(x, z)
				if gp.a > 0.5:
					_kind[_i(cell)] = _closest(gp, GROUND_LEGEND)

	for cell in ramp_cells:
		_detect_ramp(cell, ramp_cells)


## A ramp tile works out which way it goes by looking for a run of ramp tiles
## with a lower level at one end and the next level up at the other.
func _detect_ramp(cell: Vector2i, ramp_cells: Array[Vector2i]) -> void:
	for axis in [Vector2i(1, 0), Vector2i(0, 1)]:
		var start := cell
		while (start - axis) in ramp_cells:
			start -= axis
		var end := cell
		while (end + axis) in ramp_cells:
			end += axis
		var before: Vector2i = start - axis
		var after: Vector2i = end + axis
		if not in_bounds(before) or not in_bounds(after):
			continue
		var a := get_level(before)
		var b := get_level(after)
		if absi(a - b) != 1:
			continue
		var length := (end - start).x + (end - start).y + 1
		var from_start := (cell - start).x + (cell - start).y
		var uphill: Dir
		if axis.x == 1:
			uphill = Dir.EAST if b > a else Dir.WEST
		else:
			uphill = Dir.SOUTH if b > a else Dir.NORTH
		var index := from_start if b > a else length - 1 - from_start
		set_ramp(cell, mini(a, b), uphill, index, length)
		return
	push_warning("WorldGrid: ramp tile at %s doesn't connect two neighbouring levels, so it's treated as flat." % cell)
	_kind[_i(cell)] = Kind.PATH


func _closest(c: Color, legend: Dictionary) -> Variant:
	var best: Variant = null
	var best_d := INF
	for key in legend:
		var l: Color = legend[key]
		var d := Vector3(c.r - l.r, c.g - l.g, c.b - l.b).length_squared()
		if d < best_d:
			best_d = d
			best = key
	return best


func _resize(w: int, d: int) -> void:
	width = w
	depth = d
	var n := w * d
	_level.resize(n); _level.fill(0)
	_kind.resize(n); _kind.fill(Kind.GRASS)
	_ramp_dir.resize(n); _ramp_dir.fill(0)
	_ramp_idx.resize(n); _ramp_idx.fill(0)
	_ramp_len.resize(n); _ramp_len.fill(1)


# --- Building the mesh and collision ----------------------------------------

## Corner heights of a tile in metres: [north-west, north-east, south-east, south-west].
func _corners(x: int, z: int) -> PackedFloat32Array:
	var cell := Vector2i(x, z)
	if not in_bounds(cell):
		var h := -2.0 * level_height
		return PackedFloat32Array([h, h, h, h])
	var i := _i(cell)
	var level := _level[i]
	match _kind[i]:
		Kind.WATER:
			var bed := (level - 1) * level_height
			return PackedFloat32Array([bed, bed, bed, bed])
		Kind.RAMP:
			var lo := (level + float(_ramp_idx[i]) / _ramp_len[i]) * level_height
			var hi := (level + float(_ramp_idx[i] + 1) / _ramp_len[i]) * level_height
			match _ramp_dir[i]:
				Dir.NORTH: return PackedFloat32Array([hi, hi, lo, lo])
				Dir.EAST: return PackedFloat32Array([lo, hi, hi, lo])
				Dir.SOUTH: return PackedFloat32Array([lo, lo, hi, hi])
				_: return PackedFloat32Array([hi, lo, lo, hi])
	var h := level * level_height
	return PackedFloat32Array([h, h, h, h])


## For each direction: which two corners of this tile lie on that edge, and the
## matching two corners of the neighbour across it.
const EDGE_CORNERS := {
	Dir.NORTH: [[0, 1], [3, 2]],
	Dir.EAST: [[1, 2], [0, 3]],
	Dir.SOUTH: [[3, 2], [0, 1]],
	Dir.WEST: [[0, 3], [1, 2]],
}


func _queue_rebuild(reload_maps: bool = false) -> void:
	_reload_queued = _reload_queued or reload_maps
	if _rebuild_queued or not is_inside_tree():
		return
	_rebuild_queued = true
	_deferred_rebuild.call_deferred()


func _deferred_rebuild() -> void:
	_rebuild_queued = false
	if _reload_queued:
		_reload_queued = false
		load_from_maps()
	rebuild()


## Regenerates the terrain mesh and collision from the current tile data.
## Call this after changing tiles.
func rebuild() -> void:
	_ensure_nodes()
	var terrain := _Builder.new()
	var water := _Builder.new()
	var collision := PackedVector3Array()
	var origin := _origin()
	var water_y := -water_drop

	for z in depth:
		for x in width:
			var cell := Vector2i(x, z)
			var i := _i(cell)
			var kind: Kind = _kind[i] as Kind
			var c := _corners(x, z)
			var x0 := origin.x + x * TILE_SIZE
			var x1 := x0 + TILE_SIZE
			var z0 := origin.y + z * TILE_SIZE
			var z1 := z0 + TILE_SIZE
			var nw := Vector3(x0, c[0], z0)
			var ne := Vector3(x1, c[1], z0)
			var se := Vector3(x1, c[2], z1)
			var sw := Vector3(x0, c[3], z1)

			# The tile's top surface
			var col := _top_color(cell, kind)
			terrain.quad(nw, ne, se, sw, col, Vector3.UP)
			collision.append_array([nw, ne, se, nw, se, sw])

			if kind == Kind.WATER:
				var wy := _level[i] * level_height + water_y
				water.quad(Vector3(x0, wy, z0), Vector3(x1, wy, z0), Vector3(x1, wy, z1), Vector3(x0, wy, z1), Color.WHITE, Vector3.UP)

			# Cliffs, banks and waterfalls along each edge
			var pts := [[nw, ne], [ne, se], [sw, se], [nw, sw]]  # edge endpoints per Dir
			for dir in 4:
				var ncell: Vector2i = cell + DIR_OFFSETS[dir]
				var nc := _corners(ncell.x, ncell.y)
				var ec: Array = EDGE_CORNERS[dir]
				var a0 := c[ec[0][0]]
				var a1 := c[ec[0][1]]
				var b0 := nc[ec[1][0]]
				var b1 := nc[ec[1][1]]
				if absf(a0 - b0) < EPS and absf(a1 - b1) < EPS:
					continue  # seamless, walk straight across
				var p0: Vector3 = pts[dir][0]
				var p1: Vector3 = pts[dir][1]
				var normal := Vector3(DIR_OFFSETS[dir].x, 0, DIR_OFFSETS[dir].y)

				# This tile is the higher side: draw the cliff face down to the neighbour
				if a0 >= b0 - EPS and a1 >= b1 - EPS:
					var top0 := Vector3(p0.x, a0, p0.z)
					var top1 := Vector3(p1.x, a1, p1.z)
					var bot0 := Vector3(p0.x, b0, p0.z)
					var bot1 := Vector3(p1.x, b1, p1.z)
					terrain.quad_colors(top0, top1, bot1, bot0,
						[cliff_color, cliff_color, cliff_color.darkened(0.25), cliff_color.darkened(0.25)], normal)
					# Waterfall where a river drops to a lower river
					if kind == Kind.WATER and get_kind(ncell) == Kind.WATER and in_bounds(ncell):
						var hi_y := _level[i] * level_height + water_y
						var lo_y := get_level(ncell) * level_height + water_y
						water.quad(Vector3(p0.x, hi_y, p0.z), Vector3(p1.x, hi_y, p1.z),
							Vector3(p1.x, lo_y, p1.z), Vector3(p0.x, lo_y, p0.z), Color.WHITE, normal)

				# Invisible barrier, once per edge (east/south edges, plus the map border)
				if dir == Dir.EAST or dir == Dir.SOUTH or not in_bounds(ncell):
					var lo := minf(minf(a0, a1), minf(b0, b1)) - 0.1
					var hi := maxf(maxf(a0, a1), maxf(b0, b1)) + barrier_height
					var w0 := Vector3(p0.x, lo, p0.z)
					var w1 := Vector3(p1.x, lo, p1.z)
					var w2 := Vector3(p1.x, hi, p1.z)
					var w3 := Vector3(p0.x, hi, p0.z)
					collision.append_array([w0, w1, w2, w0, w2, w3])

	# Open ocean around the island (just for looks)
	for z in range(-ocean_margin, depth + ocean_margin):
		for x in range(-ocean_margin, width + ocean_margin):
			if in_bounds(Vector2i(x, z)):
				continue
			var x0 := origin.x + x * TILE_SIZE
			var z0 := origin.y + z * TILE_SIZE
			water.quad(Vector3(x0, water_y, z0), Vector3(x0 + TILE_SIZE, water_y, z0),
				Vector3(x0 + TILE_SIZE, water_y, z0 + TILE_SIZE), Vector3(x0, water_y, z0 + TILE_SIZE), Color.WHITE, Vector3.UP)

	var mesh := ArrayMesh.new()
	if terrain.count() > 0:
		terrain.commit(mesh, _get_terrain_material())
	if water.count() > 0:
		water.commit(mesh, _get_water_material())
	_mesh_instance.mesh = mesh

	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(collision)
	_collision.shape = shape

	# Re-apply the tiny-globe curve to the fresh mesh (only exists while the game runs)
	var curve := get_node_or_null("/root/WorldCurve")
	if curve:
		curve.apply_to(_mesh_instance)
	rebuilt.emit()


func _top_color(cell: Vector2i, kind: Kind) -> Color:
	var col: Color
	match kind:
		Kind.PATH: col = path_color
		Kind.SAND: col = sand_color
		Kind.RAMP: col = ramp_color
		Kind.WATER: col = riverbed_color
		_: col = grass_color.lightened(0.06 * get_level(cell))  # higher ground is a touch lighter
	if show_tile_checker and kind != Kind.WATER and (cell.x + cell.y) % 2 == 0:
		col = col.darkened(0.035)
	return col


func _get_terrain_material() -> Material:
	if _terrain_material == null:
		_terrain_material = StandardMaterial3D.new()
		_terrain_material.vertex_color_use_as_albedo = true
		_terrain_material.roughness = 1.0
	return _terrain_material


func _get_water_material() -> Material:
	if water_material:
		return water_material
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.30, 0.60, 0.80)
	m.roughness = 0.15
	water_material = m
	return m


func _ensure_nodes() -> void:
	if _mesh_instance and is_instance_valid(_mesh_instance):
		return
	# Generated nodes have no owner, so they're never saved into the scene file.
	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.name = "TerrainMesh"
	add_child(_mesh_instance, false, Node.INTERNAL_MODE_FRONT)
	_body = StaticBody3D.new()
	_body.name = "TerrainBody"
	add_child(_body, false, Node.INTERNAL_MODE_FRONT)
	_collision = CollisionShape3D.new()
	_body.add_child(_collision)


## Small helper that collects triangles for one mesh surface.
class _Builder:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()

	func count() -> int:
		return verts.size()

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, facing: Vector3) -> void:
		quad_colors(a, b, c, d, [col, col, col, col], facing)

	## Corners in order around the quad; `facing` is roughly which way it should face.
	func quad_colors(a: Vector3, b: Vector3, c: Vector3, d: Vector3, cols: Array, facing: Vector3) -> void:
		_tri(a, b, c, cols[0], cols[1], cols[2], facing)
		_tri(a, c, d, cols[0], cols[2], cols[3], facing)

	func _tri(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, facing: Vector3) -> void:
		var n := (c - a).cross(b - a)
		if n.length_squared() < 1e-10:
			return  # degenerate sliver, skip it
		if n.dot(facing) < 0.0:
			# Godot treats clockwise triangles as front-facing; flip to face the right way
			var t := b; b = c; c = t
			var tc := cb; cb = cc; cc = tc
			n = -n
		n = n.normalized()
		verts.append_array([a, b, c])
		normals.append_array([n, n, n])
		colors.append_array([ca, cb, cc])

	func commit(mesh: ArrayMesh, material: Material) -> void:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)
