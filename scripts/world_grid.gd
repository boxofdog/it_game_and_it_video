@tool
class_name WorldGrid
extends Node3D
## The tile-based world: a grid of 1 m tiles, each with a height level and a
## ground type, Animal Crossing style.
##
## Two layers make the world:
##  1. The village, hand-painted as two small images where 1 pixel = 1 tile
##     (see assets/maps/README.md for authoring instructions):
##       - height_map: which level each tile is on (0, 1, 2, 3) plus ramps and stairs
##       - ground_map: what's painted on top (path, sand, water), transparent = grass
##  2. The wilds, generated from `world_seed` (see WorldGenerator): a big lake
##     on one side and a looming conifer forest closing in the rest.
##
## From those it builds the terrain mesh, cliffs, water, trees and collision.
## Cliffs and the forest get invisible barriers; ramps and stairs are the only
## ways between levels. Stairs collide as a smooth slope (like a ramp) but are
## drawn as steps; get_step_offset() says how far the step under a point sits
## above that slope, so characters can hop up them. The lake can be waded into, but past `deadly_depth` it kills you.
##
## Game code can change tiles at runtime (terraforming, placing a pond...):
##     grid.set_kind(cell, WorldGrid.Kind.WATER)
##     grid.set_level(cell, 1)
##     grid.rebuild()

signal rebuilt

enum Kind { GRASS, PATH, SAND, WATER, RAMP, LAKE, FOREST, STAIRS }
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
	"stairs": Color8(0, 255, 255),
}
const GROUND_LEGEND := {
	Kind.PATH: Color8(200, 170, 120),
	Kind.SAND: Color8(240, 220, 150),
	Kind.WATER: Color8(32, 80, 160),
	Kind.LAKE: Color8(10, 30, 90),
	Kind.FOREST: Color8(20, 60, 30),
}

@export var height_map: Texture2D:
	set(value):
		height_map = value
		_queue_rebuild(true)
@export var ground_map: Texture2D:
	set(value):
		ground_map = value
		_queue_rebuild(true)

@export_group("Wilds (procedural)")
## Change this to get a different lake and forest. Same seed = same world.
@export var world_seed: int = 1:
	set(value):
		world_seed = value
		if not _restoring:
			_queue_rebuild(true)
## Pick a new random seed every time the game starts (the editor keeps `world_seed`).
@export var randomize_seed_on_start: bool = false
@export_tool_button("Reroll lake & forest", "RandomNumberGenerator") var _reroll_button := _reroll
@export var generate_lake: bool = true:
	set(value):
		generate_lake = value
		_queue_rebuild(true)
## Roughly how big the lake is. 1 = normal.
@export_range(0.5, 2.0, 0.05) var lake_size: float = 1.0:
	set(value):
		lake_size = value
		_queue_rebuild(true)
## How much deeper the lake gets per tile away from the shore, in metres.
@export var lake_shelf_slope: float = 0.3:
	set(value):
		lake_shelf_slope = value
		_queue_rebuild(true)
@export var lake_max_depth: float = 4.0:
	set(value):
		lake_max_depth = value
		_queue_rebuild(true)
## Water deeper than this (in metres) kills you. The water darkens toward it.
@export var deadly_depth: float = 0.8:
	set(value):
		deadly_depth = value
		_queue_rebuild()
@export var generate_forest: bool = true:
	set(value):
		generate_forest = value
		_queue_rebuild(true)
## How far the forest reaches in from the map edge, in tiles (varies between these).
@export var forest_depth_min: float = 5.0:
	set(value):
		forest_depth_min = value
		_queue_rebuild(true)
@export var forest_depth_max: float = 11.0:
	set(value):
		forest_depth_max = value
		_queue_rebuild(true)
## Chance of a lone fir on grass tiles right next to the forest (fades out further in).
@export_range(0.0, 1.0, 0.01) var lone_tree_density: float = 0.12:
	set(value):
		lone_tree_density = value
		_queue_rebuild(true)
## Fraction of forest tiles with a tree on them.
@export_range(0.0, 1.0, 0.01) var forest_density: float = 0.6:
	set(value):
		forest_density = value
		_queue_rebuild()
## Leave empty to use the built-in placeholder fir. A Blockbench model's mesh goes here.
@export var tree_mesh: Mesh:
	set(value):
		tree_mesh = value
		_queue_rebuild()

@export_group("Shape")
## How tall one level (one cliff) is, in metres.
@export var level_height: float = 1.25:
	set(value):
		level_height = value
		_queue_rebuild()
## Roughly how tall each stair step is (a flight climbs one level in whole steps).
@export var stair_rise: float = 0.25:
	set(value):
		stair_rise = value
		_queue_rebuild()
## How far below the surrounding ground painted water (ponds, rivers) sits.
@export var water_drop: float = 0.3:
	set(value):
		water_drop = value
		_queue_rebuild()
## Height of the lake's surface (just under the shore).
@export var lake_surface: float = -0.12:
	set(value):
		lake_surface = value
		_queue_rebuild()
## How far the invisible cliff barriers reach above the top of a cliff.
@export var barrier_height: float = 3.0
## How deep the solid slabs under flat ground go, and how far the boxes
## bridging their seams reach either side (see _build_slabs).
@export var slab_depth: float = 0.5
@export var slab_seam: float = 0.15
## How many tiles of forest / lake to draw past the edge of the map.
@export var outer_margin: int = 16:
	set(value):
		outer_margin = value
		_queue_rebuild()

@export_group("Look")
## Faint checkerboard on the ground so you can see the tiles. Handy while building.
@export var show_tile_checker: bool = true:
	set(value):
		show_tile_checker = value
		_queue_rebuild()
@export var grass_color := Color(0.36, 0.50, 0.30):
	set(value):
		grass_color = value
		_queue_rebuild()
@export var path_color := Color(0.55, 0.48, 0.38):
	set(value):
		path_color = value
		_queue_rebuild()
@export var shore_color := Color(0.60, 0.58, 0.53):
	set(value):
		shore_color = value
		_queue_rebuild()
@export var ramp_color := Color(0.46, 0.38, 0.30):
	set(value):
		ramp_color = value
		_queue_rebuild()
@export var stairs_color := Color(0.56, 0.54, 0.50):
	set(value):
		stairs_color = value
		_queue_rebuild()
@export var cliff_color := Color(0.47, 0.47, 0.44):
	set(value):
		cliff_color = value
		_queue_rebuild()
@export var forest_floor_color := Color(0.17, 0.24, 0.16):
	set(value):
		forest_floor_color = value
		_queue_rebuild()
@export var lakebed_color := Color(0.30, 0.30, 0.25):
	set(value):
		lakebed_color = value
		_queue_rebuild()
@export var pond_color := Color(0.30, 0.48, 0.52):
	set(value):
		pond_color = value
		_queue_rebuild()
@export var shallow_water_color := Color(0.38, 0.55, 0.55):
	set(value):
		shallow_water_color = value
		_queue_rebuild()
@export var deep_water_color := Color(0.06, 0.12, 0.17):
	set(value):
		deep_water_color = value
		_queue_rebuild()

## Static scenery and spawn locations that must stay clear of placement.
@export var reserved_tiles: Array[Rect2i] = []
var objects := WorldObjects.new()
var width: int = 0
var depth: int = 0

var _level := PackedInt32Array()
var _kind := PackedByteArray()
var _ramp_dir := PackedByteArray()  # uphill direction (Dir)
var _ramp_idx := PackedByteArray()  # which tile of the ramp this is, from the bottom
var _ramp_len := PackedByteArray()  # how many tiles long the ramp is
var _lake_depth := PackedFloat32Array()
var _tree := PackedByteArray()  # lone trees standing in the clearing

var _mesh_instance: MeshInstance3D
var _body: StaticBody3D
var _collision: CollisionShape3D
var _barriers: CollisionShape3D
var _slabs: Array[CollisionShape3D] = []
var _trees: MultiMeshInstance3D
var _tree_body: StaticBody3D
var _terrain_material: StandardMaterial3D
var _water_material: StandardMaterial3D
var _tree_material: StandardMaterial3D
var _default_tree_mesh: Mesh
var _rebuild_queued := false
var _reload_queued := false
var _restoring := false


func _ready() -> void:
	add_to_group("world_grid")
	for rect in reserved_tiles:
		for x in range(rect.position.x, rect.end.x):
			for z in range(rect.position.y, rect.end.y):
				objects.reserved[Vector2i(x, z)] = true
	if randomize_seed_on_start and not Engine.is_editor_hint():
		world_seed = randi()
	_ensure_nodes()
	_reload()
	# Setters that ran while loading (before the tree) asked for a reload;
	# this was it, so a later rebuild mustn't reload again (and drop objects).
	_reload_queued = false
	rebuild()


func _reroll() -> void:
	world_seed = randi() % 100000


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


func _clamp(cell: Vector2i) -> Vector2i:
	return Vector2i(clampi(cell.x, 0, maxi(width - 1, 0)), clampi(cell.y, 0, maxi(depth - 1, 0)))


# --- Reading and editing tiles ----------------------------------------------

func get_level(cell: Vector2i) -> int:
	return _level[_i(_clamp(cell))] if width > 0 else 0


func set_level(cell: Vector2i, level: int) -> void:
	if in_bounds(cell) and objects.id_at(cell).is_empty():
		_level[_i(cell)] = level


## Outside the map, this returns the kind of the nearest edge tile.
func get_kind(cell: Vector2i) -> Kind:
	return _kind[_i(_clamp(cell))] as Kind if width > 0 else Kind.GRASS


## Note: ramps are worked out from the height map; to add one at runtime,
## use set_ramp() instead.
func set_kind(cell: Vector2i, kind: Kind) -> void:
	if in_bounds(cell) and objects.id_at(cell).is_empty():
		_kind[_i(cell)] = kind


## Make a tile part of a ramp (or a flight of stairs). `uphill` is the direction
## you walk to go up, `index` counts from the bottom tile (0) and `length` is
## the ramp's length in tiles.
func set_ramp(cell: Vector2i, base_level: int, uphill: Dir, index: int = 0, length: int = 1, stairs: bool = false) -> void:
	if not in_bounds(cell) or not objects.id_at(cell).is_empty():
		return
	var i := _i(cell)
	_kind[i] = Kind.STAIRS if stairs else Kind.RAMP
	_level[i] = base_level
	_ramp_dir[i] = uphill
	_ramp_idx[i] = index
	_ramp_len[i] = length


## Ramps and stairs: the tiles that climb between levels.
static func is_incline(kind: Kind) -> bool:
	return kind == Kind.RAMP or kind == Kind.STAIRS


## Steps in a flight of stairs (the whole run climbs one level).
func stair_count() -> int:
	return maxi(1, roundi(level_height / maxf(stair_rise, 0.01)))


## Profile of the visible treads, extended onto the landings. The collision
## shape remains a continuous ramp. Distances increase uphill, in metres.
class StairRun:
	var bottom: Vector3
	var uphill: Vector3
	var depth: float
	var rise: float
	var count: int

	func distance(point: Vector3) -> float:
		return (point - bottom).dot(uphill)

	func offset(point: Vector3) -> float:
		var d := distance(point) / depth
		return (floorf(d) + 1.0 - d) * rise if d >= 0.0 and d < count else 0.0

	## Round each riser over a distance, so contact follows travel even if
	## the character stops or changes speed halfway through a step.
	func height(point: Vector3, lead: float, width: float) -> float:
		var d := distance(point) + lead
		var step := floorf(d / depth)
		var fraction := smoothstep(0.0, minf(width, depth), d - step * depth)
		return bottom.y + rise * clampf(step + fraction, 0.0, count)


func _local_to_cell(local_pos: Vector3) -> Vector2i:
	var origin := _origin()
	return Vector2i(floori((local_pos.x - origin.x) / TILE_SIZE), floori((local_pos.z - origin.y) / TILE_SIZE))


func stair_support(point: Vector3) -> StairRun:
	var inv := global_transform.affine_inverse()
	var local := inv * point
	var run := _stair_run_at_cell(_local_to_cell(local))
	if run:
		return run
	# A reaching hand or foot can be on the stairs before the body.
	for offset in DIR_OFFSETS:
		var direction := Vector3(offset.x, 0, offset.y)
		var nearby := _stair_run_at_cell(_local_to_cell(local + inv.basis * (direction * 0.5)))
		if nearby and nearby.uphill == direction:
			return nearby
	return null


func stair_run_at(point: Vector3) -> StairRun:
	return _stair_run_at_cell(world_to_cell(point))


func _stair_run_at_cell(cell: Vector2i) -> StairRun:
	if not in_bounds(cell) or get_kind(cell) != Kind.STAIRS:
		return null
	var i := _i(cell)
	var dir: Vector2i = DIR_OFFSETS[_ramp_dir[i]]
	var run := StairRun.new()
	run.uphill = Vector3(dir.x, 0, dir.y)
	run.bottom = cell_to_world(cell) - run.uphill * ((_ramp_idx[i] + 0.5) * TILE_SIZE)
	run.bottom.y = global_position.y + _level[i] * level_height
	run.count = stair_count()
	run.depth = _ramp_len[i] * TILE_SIZE / run.count
	run.rise = level_height / run.count
	return run


func get_step_offset(world_pos: Vector3) -> float:
	var run := stair_run_at(world_pos)
	if run == null:
		return 0.0
	return run.offset(world_pos)


func ramp_direction(cell: Vector2i) -> Dir:
	return _ramp_dir[_i(cell)] as Dir


## How deep the lakebed is under the lake's surface at this tile, in metres.
func get_lake_depth(cell: Vector2i) -> float:
	return _lake_depth[_i(_clamp(cell))] if width > 0 else 0.0


func set_lake_depth(cell: Vector2i, metres: float) -> void:
	if in_bounds(cell) and objects.id_at(cell).is_empty():
		_lake_depth[_i(cell)] = metres


func has_tree(cell: Vector2i) -> bool:
	return in_bounds(cell) and _tree[_i(cell)] == 1


func set_tree(cell: Vector2i, value: bool) -> void:
	if in_bounds(cell) and objects.id_at(cell).is_empty():
		_tree[_i(cell)] = 1 if value else 0


## Can the player (or a villager) stand on this tile? (Deep lake counts as
## walkable: it's just a very bad idea.)
func is_walkable(cell: Vector2i) -> bool:
	if not in_bounds(cell):
		return false
	var k := get_kind(cell)
	return k != Kind.WATER and k != Kind.FOREST and not has_tree(cell) and objects.id_at(cell).is_empty()


## Ground you can move across freely, ignoring individual trees (they have
## their own round collision). Forest, rivers and off-map are not.
func _open_ground(cell: Vector2i) -> bool:
	if not in_bounds(cell):
		return false
	var k := get_kind(cell)
	return k != Kind.WATER and k != Kind.FOREST


## How deep the lake water is above a point, in metres (0 if not in the lake).
func get_water_depth_at(world_pos: Vector3) -> float:
	var cell := world_to_cell(world_pos)
	if not in_bounds(cell) or get_kind(cell) != Kind.LAKE:
		return 0.0
	var surface := (global_transform * Vector3(0, lake_surface, 0)).y
	return maxf(0.0, surface - world_pos.y)


## Height of the ground at the centre of a tile (riverbed for water, middle of a ramp).
func get_surface_height(cell: Vector2i) -> float:
	var c := _corners(cell.x, cell.y)
	return (c[0] + c[1] + c[2] + c[3]) * 0.25


func _i(cell: Vector2i) -> int:
	return cell.y * width + cell.x


# --- Loading ----------------------------------------------------------------

func _reload() -> void:
	load_from_maps()
	WorldGenerator.generate(self)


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
	var stair_cells: Array[Vector2i] = []
	for z in depth:
		for x in width:
			var cell := Vector2i(x, z)
			var key: String = _closest(himg.get_pixel(x, z), HEIGHT_LEGEND)
			if key == "ramp":
				ramp_cells.append(cell)
			elif key == "stairs":
				stair_cells.append(cell)
			else:
				_level[_i(cell)] = int(key.trim_prefix("level_"))
			if gimg and x < gimg.get_width() and z < gimg.get_height():
				var gp := gimg.get_pixel(x, z)
				if gp.a > 0.5:
					_kind[_i(cell)] = _closest(gp, GROUND_LEGEND)

	for cell in ramp_cells:
		_detect_ramp(cell, ramp_cells)
	for cell in stair_cells:
		_detect_ramp(cell, stair_cells, true)
	_shelve_painted_lake()


## A painted lake sits on level 0 and shelves away from its shore like the
## generated one (`lake_shelf_slope` deeper per tile, down to `lake_max_depth`).
func _shelve_painted_lake() -> void:
	var mask := PackedByteArray()
	mask.resize(width * depth)
	for i in mask.size():
		mask[i] = 1 if _kind[i] == Kind.LAKE else 0
	if mask.count(1) > 0:
		WorldGenerator.shelve_lake(self, mask)


## A ramp (or stairs) tile works out which way it goes by looking for a run of
## such tiles with a lower level at one end and the next level up at the other.
func _detect_ramp(cell: Vector2i, ramp_cells: Array[Vector2i], stairs: bool = false) -> void:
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
		set_ramp(cell, mini(a, b), uphill, index, length, stairs)
		return
	push_warning("WorldGrid: ramp/stairs tile at %s doesn't connect two neighbouring levels, so it's treated as flat." % cell)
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
	objects.clear()
	width = w
	depth = d
	var n := w * d
	_level.resize(n); _level.fill(0)
	_kind.resize(n); _kind.fill(Kind.GRASS)
	_ramp_dir.resize(n); _ramp_dir.fill(0)
	_ramp_idx.resize(n); _ramp_idx.fill(0)
	_ramp_len.resize(n); _ramp_len.fill(1)
	_lake_depth.resize(n); _lake_depth.fill(0.0)
	_tree.resize(n); _tree.fill(0)


# --- Building the mesh and collision ----------------------------------------

## Corner heights of a tile in metres: [north-west, north-east, south-east, south-west].
## Outside the map, tiles copy the nearest edge tile.
func _corners(x: int, z: int) -> PackedFloat32Array:
	if width == 0:
		return PackedFloat32Array([0, 0, 0, 0])
	var cell := _clamp(Vector2i(x, z))
	var i := _i(cell)
	var level := _level[i]
	match _kind[i]:
		Kind.WATER:
			var bed := (level - 1) * level_height
			return PackedFloat32Array([bed, bed, bed, bed])
		Kind.LAKE:
			# Each corner averages the tiles around it, so the lakebed is a smooth
			# slope. Corners touching dry land stay at shore height: no seams.
			return PackedFloat32Array([_lake_corner(x, z), _lake_corner(x + 1, z), _lake_corner(x + 1, z + 1), _lake_corner(x, z + 1)])
		Kind.RAMP, Kind.STAIRS:
			var lo := (level + float(_ramp_idx[i]) / _ramp_len[i]) * level_height
			var hi := (level + float(_ramp_idx[i] + 1) / _ramp_len[i]) * level_height
			match _ramp_dir[i]:
				Dir.NORTH: return PackedFloat32Array([hi, hi, lo, lo])
				Dir.EAST: return PackedFloat32Array([lo, hi, hi, lo])
				Dir.SOUTH: return PackedFloat32Array([lo, lo, hi, hi])
				_: return PackedFloat32Array([hi, lo, lo, hi])
	var h := level * level_height
	return PackedFloat32Array([h, h, h, h])


## Lakebed height at a grid corner (corner x, z sits between tiles x-1..x, z-1..z).
func _lake_corner(cx: int, cz: int) -> float:
	var total := 0.0
	for off in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]:
		var c := _clamp(Vector2i(cx, cz) + off)
		if _kind[_i(c)] != Kind.LAKE:
			return _level[_i(c)] * level_height
		total += _lake_depth[_i(c)]
	return -total * 0.25


## For each direction: which two corners of this tile lie on that edge, and the
## matching two corners of the neighbour across it.
const EDGE_CORNERS := {
	Dir.NORTH: [[0, 1], [3, 2]],
	Dir.EAST: [[1, 2], [0, 3]],
	Dir.SOUTH: [[3, 2], [0, 1]],
	Dir.WEST: [[0, 3], [1, 2]],
}


## Rebuild the terrain at the end of the frame (e.g. after placing or
## removing something sunk into the ground).
func queue_rebuild() -> void:
	_queue_rebuild()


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
		_reload()
	rebuild()


## Regenerates the terrain mesh, trees and collision from the current tile
## data. Call this after changing tiles.
func rebuild() -> void:
	_ensure_nodes()
	var terrain := _Builder.new()
	var water := _Builder.new()
	var collision := PackedVector3Array()
	var barriers := PackedVector3Array()
	var origin := _origin()
	var holes := objects.insets(self)

	for z in range(-outer_margin, depth + outer_margin):
		for x in range(-outer_margin, width + outer_margin):
			var cell := Vector2i(x, z)
			var inside := in_bounds(cell)
			var kind := get_kind(cell)
			var c := _corners(x, z)
			var x0 := origin.x + x * TILE_SIZE
			var x1 := x0 + TILE_SIZE
			var z0 := origin.y + z * TILE_SIZE
			var z1 := z0 + TILE_SIZE
			var nw := Vector3(x0, c[0], z0)
			var ne := Vector3(x1, c[1], z0)
			var se := Vector3(x1, c[2], z1)
			var sw := Vector3(x0, c[3], z1)

			# The tile's top surface (stairs draw steps but collide as a slope)
			if kind == Kind.STAIRS and inside:
				_build_steps(terrain, cell, x0, z0)
			elif inside and objects.is_inset(cell):
				pass  # the hole round an inset is drawn whole, below
			else:
				terrain.quad(nw, ne, se, sw, _top_color(cell, kind), Vector3.UP)
			if inside:
				collision.append_array([nw, ne, se, nw, se, sw])

			# Water surfaces
			if kind == Kind.WATER and inside:
				var wy := _level[_i(cell)] * level_height - water_drop
				water.quad(Vector3(x0, wy, z0), Vector3(x1, wy, z0), Vector3(x1, wy, z1), Vector3(x0, wy, z1), pond_color, Vector3.UP)
			elif kind == Kind.LAKE:
				var ly := lake_surface
				water.quad_colors(Vector3(x0, ly, z0), Vector3(x1, ly, z0), Vector3(x1, ly, z1), Vector3(x0, ly, z1),
					[_water_color(c[0]), _water_color(c[1]), _water_color(c[2]), _water_color(c[3])], Vector3.UP)

			if not inside:
				continue

			# Cliffs, banks, waterfalls and barriers along each edge
			var pts := [[nw, ne], [ne, se], [sw, se], [nw, sw]]  # edge endpoints per Dir
			for dir in 4:
				var ncell: Vector2i = cell + DIR_OFFSETS[dir]
				var nc := _corners(ncell.x, ncell.y)
				var ec: Array = EDGE_CORNERS[dir]
				var a0 := c[ec[0][0]]
				var a1 := c[ec[0][1]]
				var b0 := nc[ec[1][0]]
				var b1 := nc[ec[1][1]]
				var level_seam := absf(a0 - b0) < EPS and absf(a1 - b1) < EPS
				var walk_change := _open_ground(cell) != _open_ground(ncell)
				if level_seam and not walk_change and in_bounds(ncell):
					continue  # seamless, walk straight across
				var p0: Vector3 = pts[dir][0]
				var p1: Vector3 = pts[dir][1]
				var normal := Vector3(DIR_OFFSETS[dir].x, 0, DIR_OFFSETS[dir].y)

				# This tile is the higher side: draw the cliff face down to the neighbour
				if not level_seam and a0 >= b0 - EPS and a1 >= b1 - EPS:
					var top0 := Vector3(p0.x, a0, p0.z)
					var top1 := Vector3(p1.x, a1, p1.z)
					var bot0 := Vector3(p0.x, b0, p0.z)
					var bot1 := Vector3(p1.x, b1, p1.z)
					terrain.quad_colors(top0, top1, bot1, bot0,
						[cliff_color, cliff_color, cliff_color.darkened(0.3), cliff_color.darkened(0.3)], normal)
					# Waterfall where a river drops to a lower river
					if kind == Kind.WATER and get_kind(ncell) == Kind.WATER and in_bounds(ncell):
						var hi_y := _level[_i(cell)] * level_height - water_drop
						var lo_y := get_level(ncell) * level_height - water_drop
						water.quad(Vector3(p0.x, hi_y, p0.z), Vector3(p1.x, hi_y, p1.z),
							Vector3(p1.x, lo_y, p1.z), Vector3(p0.x, lo_y, p0.z), pond_color.lightened(0.2), normal)

				# Invisible barrier: wherever heights jump, or you'd step from
				# walkable ground into forest/river. Once per edge. The part
				# that can be seen, a cliff's face, is solid terrain under it.
				if dir == Dir.EAST or dir == Dir.SOUTH or not in_bounds(ncell):
					var lo := minf(minf(a0, a1), minf(b0, b1)) - 0.1
					var hi := maxf(maxf(a0, a1), maxf(b0, b1)) + barrier_height
					var w0 := Vector3(p0.x, lo, p0.z)
					var w1 := Vector3(p1.x, lo, p1.z)
					var m0 := Vector3(p0.x, maxf(a0, b0), p0.z)
					var m1 := Vector3(p1.x, maxf(a1, b1), p1.z)
					var w2 := Vector3(p1.x, hi, p1.z)
					var w3 := Vector3(p0.x, hi, p0.z)
					collision.append_array([w0, w1, m1, w0, m1, m0])
					barriers.append_array([m0, m1, w2, m0, w2, w3])

	for hole in holes:
		_build_hole(terrain, hole)

	var mesh := ArrayMesh.new()
	if terrain.count() > 0:
		terrain.commit(mesh, _get_terrain_material())
	if water.count() > 0:
		water.commit(mesh, _get_water_material())
	_mesh_instance.mesh = mesh

	_collision.shape = _faces_shape(collision)
	_barriers.shape = _faces_shape(barriers)
	_build_slabs()

	_build_trees()

	# Re-apply the tiny-globe curve to the fresh meshes (only exists while the game runs)
	var curve := get_node_or_null("/root/WorldCurve")
	if curve:
		curve.apply_to(_mesh_instance)
		curve.apply_to(_trees)
	rebuilt.emit()


static func _faces_shape(faces: PackedVector3Array) -> ConcavePolygonShape3D:
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	return shape


## The invisible barriers' body, for rays that should only meet what can be
## seen (whatever the player points at) to leave out.
func barrier_rid() -> RID:
	_ensure_nodes()
	return (_barriers.get_parent() as StaticBody3D).get_rid()


## Back flat ground with solid boxes under its surface, so small or thin
## things can't sink through the paper-thin triangles (a thin dropped stick
## often fell through them). Flat tiles at the same height merge into as few
## big rectangles as fit, and a narrow box straddles each seam between two of
## them: along a bare seam each slab pushes a sunk thing out sideways, and
## the two cancel. Slopes, stairs and inset holes keep only the surface.
func _build_slabs() -> void:
	for slab in _slabs:
		slab.queue_free()
	_slabs.clear()
	var tops := {}  # cell -> its flat top's height
	for z in depth:
		for x in width:
			var cell := Vector2i(x, z)
			if _kind[_i(cell)] in [Kind.RAMP, Kind.STAIRS] or objects.is_inset(cell):
				continue
			var c := _corners(x, z)
			if c[0] == c[1] and c[0] == c[2] and c[0] == c[3]:
				tops[cell] = c[0]
	var owner_of := {}  # cell -> which slab it's in
	for z in depth:
		for x in width:
			var start := Vector2i(x, z)
			if not tops.has(start) or owner_of.has(start):
				continue
			var h: float = tops[start]
			var free_at := func(cell: Vector2i) -> bool:
				return tops.get(cell, NAN) == h and not owner_of.has(cell)
			var across := 1
			while free_at.call(start + Vector2i(across, 0)):
				across += 1
			var down := 1
			while range(across).all(func(i: int) -> bool: return free_at.call(start + Vector2i(i, down))):
				down += 1
			for j in down:
				for i in across:
					owner_of[start + Vector2i(i, j)] = _slabs.size()
			_add_slab(Rect2(Vector2(x, z), Vector2(across, down)), h)
	for along: Vector2i in [Vector2i(0, 1), Vector2i(1, 0)]:
		_bridge_seams(tops, owner_of, along)


# Narrow boxes across the seams between slabs that run `along` (a seam on
# the west edge of cells runs along +Z). Each straddles a run of seam
# `slab_seam` either side, and carries on that far past an end where the
# ground beyond is the same flat height.
func _bridge_seams(tops: Dictionary, owner_of: Dictionary, along: Vector2i) -> void:
	var across := Vector2i(along.y, along.x)
	var seam_at := func(cell: Vector2i) -> bool:
		var other := cell - across
		return owner_of.has(cell) and owner_of.has(other) and owner_of[cell] != owner_of[other] \
				and tops[cell] == tops[other]
	var flat_pair := func(cell: Vector2i, h: float) -> bool:
		return tops.get(cell, NAN) == h and tops.get(cell - across, NAN) == h
	var reach := slab_seam / TILE_SIZE
	for cell: Vector2i in owner_of:
		if not seam_at.call(cell):
			continue
		var h: float = tops[cell]
		if seam_at.call(cell - along) and tops[cell - along] == h:
			continue  # not the first cell of a run
		var length := 1
		while seam_at.call(cell + along * length) and tops[cell + along * length] == h:
			length += 1
		var lead := reach if flat_pair.call(cell - along, h) else 0.0
		var tail := reach if flat_pair.call(cell + along * length, h) else 0.0
		var from := Vector2(cell) - Vector2(along) * lead - Vector2(across) * reach
		var size := Vector2(along) * (length + lead + tail) + Vector2(across) * reach * 2.0
		_add_slab(Rect2(from, size), h)


# A solid box under `cells` (a rectangle in tile units) whose top is at `top`.
func _add_slab(cells: Rect2, top: float) -> void:
	var box := BoxShape3D.new()
	box.size = Vector3(cells.size.x * TILE_SIZE, slab_depth, cells.size.y * TILE_SIZE)
	var slab := CollisionShape3D.new()
	slab.shape = box
	var middle := _origin() + cells.get_center() * TILE_SIZE
	slab.position = Vector3(middle.x, top - slab_depth * 0.5, middle.y)
	_body.add_child(slab)
	_slabs.append(slab)


## The ground round an oval hole: the footprint's flat top with the oval cut
## out of it. The footprint's edge has points only at tile corners (as its
## neighbours' edges do, so the tiny globe bends them alike: no cracks), the
## oval has the pond banks' own points (WorldObjects.INSET_SEGMENTS), and the
## two are zipped together in angle order. Each triangle takes the shade of
## the tile it's mostly in.
func _build_hole(terrain: _Builder, hole: Dictionary) -> void:
	var rect: Rect2 = hole.rect
	var c: Vector2 = hole.centre
	var r: Vector2 = hole.radii
	var h: float = hole.height
	var angle_of := func(p: Vector2) -> float:
		return fposmod(atan2((p.y - c.y) / r.y, (p.x - c.x) / r.x), TAU)
	var outer: Array[Vector2] = []
	var nx := roundi(rect.size.x / TILE_SIZE)
	var nz := roundi(rect.size.y / TILE_SIZE)
	for i in nx:
		outer.append(rect.position + Vector2(i, 0) * TILE_SIZE)
	for i in nz:
		outer.append(rect.position + Vector2(nx, i) * TILE_SIZE)
	for i in nx:
		outer.append(rect.position + Vector2(nx - i, nz) * TILE_SIZE)
	for i in nz:
		outer.append(rect.position + Vector2(0, nz - i) * TILE_SIZE)
	outer.sort_custom(func(a: Vector2, b: Vector2) -> bool: return angle_of.call(a) < angle_of.call(b))
	var inner: Array[Vector2] = []
	var segments: int = WorldObjects.INSET_SEGMENTS
	for i in segments:
		var a := TAU * i / segments
		inner.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	var oa: Array[float] = []
	for p in outer:
		oa.append(angle_of.call(p))
	var origin := _origin()
	var i := 0
	var j := 0
	var n := outer.size()
	while i < n or j < segments:
		var next_outer: float = oa[(i + 1) % n] + TAU * float((i + 1) / n) if i < n else INF
		var next_inner := TAU * (j + 1) / segments if j < segments else INF
		var tri: Array[Vector2]
		if next_outer < next_inner:
			tri = [outer[i % n], outer[(i + 1) % n], inner[j % segments]]
			i += 1
		else:
			tri = [outer[i % n], inner[(j + 1) % segments], inner[j % segments]]
			j += 1
		var mid := (tri[0] + tri[1] + tri[2]) / 3.0
		var cell := Vector2i(floori((mid.x - origin.x) / TILE_SIZE), floori((mid.y - origin.y) / TILE_SIZE))
		var col := _top_color(cell, get_kind(cell))
		terrain._tri(Vector3(tri[0].x, h, tri[0].y), Vector3(tri[1].x, h, tri[1].y), Vector3(tri[2].x, h, tri[2].y), col, col, col, Vector3.UP)


## Treads, risers and side faces of one stairs tile. Each tread sits at the
## top of its stretch of the slope, so the slope (collision) is never above it.
func _build_steps(terrain: _Builder, cell: Vector2i, x0: float, z0: float) -> void:
	var i := _i(cell)
	var dir: int = _ramp_dir[i]
	var base := _level[i] * level_height
	var n := stair_count()
	var u_lo := float(_ramp_idx[i]) / _ramp_len[i]
	var u_hi := float(_ramp_idx[i] + 1) / _ramp_len[i]
	var up := Vector3(DIR_OFFSETS[dir].x, 0, DIR_OFFSETS[dir].y)
	var across := Vector3(-up.z, 0, up.x).abs()
	# Point on this tile: s along the uphill run (0..1), t across it (0..1).
	var at := func(s: float, t: float, h: float) -> Vector3:
		var fx := s if dir == Dir.EAST else (1.0 - s if dir == Dir.WEST else t)
		var fz := s if dir == Dir.SOUTH else (1.0 - s if dir == Dir.NORTH else t)
		return Vector3(x0 + fx * TILE_SIZE, h, z0 + fz * TILE_SIZE)
	var s_of := func(u: float) -> float: return (u - u_lo) / (u_hi - u_lo)
	var cuts: Array[float] = [u_lo]
	for j in range(ceili(u_lo * n + EPS), n):
		if float(j) / n < u_hi - EPS:
			cuts.append(float(j) / n)
	cuts.append(u_hi)
	var tread_col := stairs_color
	var riser_col := stairs_color.darkened(0.25)
	var side_col := cliff_color
	for c in cuts.size() - 1:
		var ua: float = cuts[c]
		var ub: float = cuts[c + 1]
		var k := mini(floori((ua + ub) * 0.5 * n), n - 1)
		var y := base + float(k + 1) / n * level_height
		var sa: float = s_of.call(ua)
		var sb: float = s_of.call(ub)
		var col := tread_col if (k % 2 == 0) else tread_col.darkened(0.04)
		terrain.quad(at.call(sa, 0.0, y), at.call(sb, 0.0, y), at.call(sb, 1.0, y), at.call(sa, 1.0, y), col, Vector3.UP)
		# Riser at the front of this tread, from the tread below (or the ground).
		if absf(ua * n - roundf(ua * n)) < EPS * n:
			var below := base + float(k) / n * level_height
			terrain.quad(at.call(sa, 0.0, below), at.call(sa, 1.0, below), at.call(sa, 1.0, y), at.call(sa, 0.0, y), riser_col, -up)
		# Sides: from the slope up to the tread.
		for t in [0.0, 1.0]:
			var ya := base + ua * level_height
			var yb := base + ub * level_height
			terrain.quad(at.call(sa, t, ya), at.call(sb, t, yb), at.call(sb, t, y), at.call(sa, t, y), side_col,
				across * (1.0 if t > 0.5 else -1.0))


func _build_trees() -> void:
	var transforms: Array[Transform3D] = []
	for child in _tree_body.get_children():
		child.free()
	var origin := _origin()
	var rng := RandomNumberGenerator.new()
	var lone_shape := CylinderShape3D.new()
	lone_shape.radius = 0.35
	lone_shape.height = 3.0
	for z in range(-outer_margin, depth + outer_margin):
		for x in range(-outer_margin, width + outer_margin):
			var cell := Vector2i(x, z)
			var forest := get_kind(cell) == Kind.FOREST
			var lone := has_tree(cell)
			if not forest and not lone:
				continue
			# A per-tile random stream, so trees stay put when other tiles change
			rng.seed = hash(Vector3i(x, z, world_seed))
			if forest and rng.randf() > forest_density:
				continue
			var depth_in := 0.0  # trees get taller the deeper into the forest they are
			if forest:
				var edge := mini(mini(x, z), mini(width - 1 - x, depth - 1 - z))
				depth_in = clampf((forest_depth_max - edge) / forest_depth_max, 0.0, 1.5)
			var s := rng.randf_range(0.8, 1.05) + depth_in * 0.35
			var jitter := Vector2(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3)) if forest else Vector2.ZERO
			var pos := Vector3(origin.x + (x + 0.5 + jitter.x) * TILE_SIZE, get_surface_height(cell), origin.y + (z + 0.5 + jitter.y) * TILE_SIZE)
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * rng.randf_range(0.9, 1.1), s * rng.randf_range(0.95, 1.3), s))
			transforms.append(Transform3D(basis, pos))
			if lone:
				# Lone trees in the clearing need their own collision
				var col := CollisionShape3D.new()
				col.shape = lone_shape
				col.position = pos + Vector3(0, 1.5, 0)
				_tree_body.add_child(col)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = tree_mesh if tree_mesh else _get_default_tree_mesh()
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	_trees.multimesh = mm
	if tree_mesh == null:
		_trees.material_override = _get_tree_material()
	else:
		_trees.material_override = null


func _water_color(bed_height: float) -> Color:
	var d := lake_surface - bed_height
	# Gentle at first, then a sharp darkening as it nears the deadly depth
	var t := clampf(d / deadly_depth, 0.0, 1.4)
	t = smoothstep(0.0, 1.0, t * 0.75) if t < 1.0 else 0.6 + 0.4 * clampf((t - 1.0) / 0.4, 0.0, 1.0)
	return shallow_water_color.lerp(deep_water_color, t)


func _top_color(cell: Vector2i, kind: Kind) -> Color:
	var col: Color
	match kind:
		Kind.PATH: col = path_color
		Kind.SAND: col = shore_color
		Kind.RAMP: col = ramp_color
		Kind.STAIRS: col = stairs_color
		Kind.WATER, Kind.LAKE: col = lakebed_color
		Kind.FOREST: col = forest_floor_color
		_: col = grass_color.lightened(0.06 * get_level(cell))  # higher ground is a touch lighter
	if show_tile_checker and in_bounds(cell) and kind != Kind.WATER and kind != Kind.LAKE and kind != Kind.FOREST and (cell.x + cell.y) % 2 == 0:
		col = col.darkened(0.035)
	# Terrain is opaque. Its spare vertex alpha records how dry a surface stays.
	match kind:
		Kind.GRASS: col.a = 0.0
		Kind.FOREST: col.a = 0.55
		_: col.a = 1.0
	return col


static func _vertex_color_material(roughness: float, occlusion_fade := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = roughness
	if occlusion_fade:
		# Fade out (dithered) when standing between the camera and the player
		m.set_meta("occlusion_fade", true)
	return m


func _get_terrain_material() -> Material:
	if _terrain_material == null:
		_terrain_material = _vertex_color_material(1.0)
		_terrain_material.set_meta("terrain_dew", true)
	return _terrain_material


func _get_water_material() -> Material:
	if _water_material == null:
		_water_material = _vertex_color_material(0.12)
	return _water_material


func _get_tree_material() -> Material:
	if _tree_material == null:
		_tree_material = _vertex_color_material(1.0, true)
	return _tree_material


func _get_default_tree_mesh() -> Mesh:
	if _default_tree_mesh == null:
		_default_tree_mesh = ConiferMesh.build()
	return _default_tree_mesh


## The ground's mesh (terrain surface first, then water), rebuilt with the
## grid: things that drape over the ground (the mist) share it.
func terrain_mesh_instance() -> MeshInstance3D:
	_ensure_nodes()
	return _mesh_instance


func _ensure_nodes() -> void:
	if _mesh_instance and is_instance_valid(_mesh_instance):
		return
	# Generated nodes are "internal" and have no owner, so they're never saved
	# into the scene file; they're rebuilt from the tile data every time.
	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.name = "TerrainMesh"
	add_child(_mesh_instance, false, Node.INTERNAL_MODE_FRONT)
	_body = StaticBody3D.new()
	_body.name = "TerrainBody"
	add_child(_body, false, Node.INTERNAL_MODE_FRONT)
	_collision = CollisionShape3D.new()
	_body.add_child(_collision)
	var barrier_body := StaticBody3D.new()
	barrier_body.name = "BarrierBody"
	add_child(barrier_body, false, Node.INTERNAL_MODE_FRONT)
	_barriers = CollisionShape3D.new()
	barrier_body.add_child(_barriers)
	_trees = MultiMeshInstance3D.new()
	_trees.name = "Trees"
	add_child(_trees, false, Node.INTERNAL_MODE_FRONT)
	_tree_body = StaticBody3D.new()
	_tree_body.name = "TreeBody"
	add_child(_tree_body, false, Node.INTERNAL_MODE_FRONT)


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
