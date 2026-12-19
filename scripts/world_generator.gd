class_name WorldGenerator
extends RefCounted
## The procedural "wilds" laid over the hand-painted village map:
##   - a big lake pushing in from one side of the map, with a pebbly shore
##     and a lakebed that shelves away into deadly depths
##   - a dense, impassable conifer forest closing in the remaining edges
##   - a few lone firs straggling out from the forest into the clearing
##
## Everything comes from `grid.world_seed`, so the same seed always gives the
## same world. The generator steers clear of anything the village needs:
## paths, ramps, painted water, cliffs, and any node in the "keep_clear" group
## (houses, the altar, the player's spawn...).

const KEEP_CLEAR_GROUP := "keep_clear"
const TREE_BLOCKED_KINDS := [WorldGrid.Kind.PATH, WorldGrid.Kind.RAMP, WorldGrid.Kind.STAIRS, WorldGrid.Kind.WATER, WorldGrid.Kind.LAKE]


static func generate(grid: WorldGrid) -> void:
	var w := grid.width
	var d := grid.depth
	if w == 0 or d == 0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = grid.world_seed
	var noise := FastNoiseLite.new()
	noise.seed = grid.world_seed
	noise.frequency = 0.07

	var protected := _protected_cells(grid)
	if grid.generate_lake:
		_make_lake(grid, rng, noise, protected)
	if grid.generate_forest:
		_make_forest(grid, noise, protected)
		_scatter_lone_trees(grid, rng, protected)


## Set every lake tile in `mask` to level 0 and shelve its depth away from shore.
static func shelve_lake(grid: WorldGrid, mask: PackedByteArray, mark_lake := false) -> void:
	var w := grid.width
	var d := grid.depth
	var dist := _distance_from_shore(mask, w, d)
	for z in d:
		for x in w:
			var i := z * w + x
			if mask[i] == 1:
				var cell := Vector2i(x, z)
				if mark_lake:
					grid.set_kind(cell, WorldGrid.Kind.LAKE)
				grid.set_level(cell, 0)
				grid.set_lake_depth(cell, minf(grid.lake_max_depth, dist[i] * grid.lake_shelf_slope))


# --- What must stay untouched -----------------------------------------------

static func _protected_cells(grid: WorldGrid) -> PackedByteArray:
	var w := grid.width
	var prot := PackedByteArray()
	prot.resize(w * grid.depth)
	for z in grid.depth:
		for x in w:
			var k := grid.get_kind(Vector2i(x, z))
			if k == WorldGrid.Kind.PATH or WorldGrid.is_incline(k) or k == WorldGrid.Kind.WATER:
				prot[z * w + x] = 1
	if grid.is_inside_tree():
		for node in grid.get_tree().get_nodes_in_group(KEEP_CLEAR_GROUP):
			if not node is Node3D:
				continue
			var centre := grid.world_to_cell(node.global_position)
			var r: int = node.get_meta("keep_clear_radius", 3)
			for dz in range(-r, r + 1):
				for dx in range(-r, r + 1):
					var c := centre + Vector2i(dx, dz)
					if grid.in_bounds(c) and dx * dx + dz * dz <= r * r + r:
						prot[c.y * w + c.x] = 1
	return prot


# --- The lake ---------------------------------------------------------------

static func _make_lake(grid: WorldGrid, rng: RandomNumberGenerator, noise: FastNoiseLite, protected: PackedByteArray) -> void:
	var w := grid.width
	var d := grid.depth

	# The lake may only sit on flat ground-level land, a couple of tiles away
	# from any cliff or ramp, so its shore is always a gentle walk-in beach.
	var allowed := PackedByteArray()
	allowed.resize(w * d)
	for z in d:
		for x in w:
			var ok := protected[z * w + x] == 0
			if ok:
				for dz in range(-2, 3):
					for dx in range(-2, 3):
						var c := Vector2i(x + dx, z + dz)
						if grid.in_bounds(c) and (grid.get_level(c) != 0 or WorldGrid.is_incline(grid.get_kind(c))):
							ok = false
							break
					if not ok:
						break
			allowed[z * w + x] = 1 if ok else 0

	# Try each side in a random order; take the first that fits a decent lake.
	var sides := [0, 1, 2, 3]  # north, east, south, west
	for i in range(sides.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = sides[i]; sides[i] = sides[j]; sides[j] = t

	var best := PackedByteArray()
	var best_count := 0
	var min_count := int(w * d * 0.06 * grid.lake_size)
	for side in sides:
		var along_len := w if side % 2 == 0 else d
		var centre := rng.randf_range(0.3, 0.7) * along_len
		var r_along := rng.randf_range(0.22, 0.32) * along_len * grid.lake_size
		var r_in := rng.randf_range(0.20, 0.30) * (d if side % 2 == 0 else w) * grid.lake_size
		var mask := PackedByteArray()
		mask.resize(w * d)
		for z in d:
			for x in w:
				if allowed[z * w + x] == 0:
					continue
				var uv := _side_coords(side, x, z, w, d)  # u: along the edge, v: distance in from it
				var e := Vector2((uv.x - centre) / r_along, uv.y / r_in).length()
				var wobble := 1.0 + 0.3 * noise.get_noise_2d(x * 1.0, z * 1.0)
				if e < wobble:
					mask[z * w + x] = 1
		mask = _keep_edge_connected(mask, side, w, d)
		var count := mask.count(1)
		if count > best_count:
			best = mask
			best_count = count
		if count >= min_count:
			break
	if best_count == 0:
		push_warning("WorldGenerator: no room for a lake anywhere on this map.")
		return

	# Fill it in, then work out how deep each tile is: the further from the
	# shore, the deeper, until it bottoms out.
	shelve_lake(grid, best, true)

	# Pebbly shore: one to two tiles of it around the water
	for z in d:
		for x in w:
			var cell := Vector2i(x, z)
			if grid.get_kind(cell) != WorldGrid.Kind.GRASS or protected[z * w + x] == 1:
				continue
			var reach := 2 if noise.get_noise_2d(x * 3.0 + 100.0, z * 3.0) > 0.0 else 1
			var shore := false
			for dz in range(-reach, reach + 1):
				for dx in range(-reach, reach + 1):
					var n := cell + Vector2i(dx, dz)
					if grid.in_bounds(n) and grid.get_kind(n) == WorldGrid.Kind.LAKE:
						grid.set_kind(cell, WorldGrid.Kind.SAND)
						shore = true
						break
				if shore:
					break


static func _side_coords(side: int, x: int, z: int, w: int, d: int) -> Vector2:
	match side:
		0: return Vector2(x, z)              # north edge: in = +z
		1: return Vector2(z, w - 1 - x)      # east edge: in = -x
		2: return Vector2(x, d - 1 - z)      # south edge: in = -z
		_: return Vector2(z, x)              # west edge: in = +x


## Only keep lake tiles connected to the chosen map edge, so there are no
## stray puddles left behind where the lake dodged around the village.
static func _keep_edge_connected(mask: PackedByteArray, side: int, w: int, d: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(w * d)
	var queue: Array[Vector2i] = []
	for z in d:
		for x in w:
			if mask[z * w + x] == 1 and _side_coords(side, x, z, w, d).y == 0:
				queue.append(Vector2i(x, z))
				out[z * w + x] = 1
	while not queue.is_empty():
		var c: Vector2i = queue.pop_back()
		for off in WorldGrid.DIR_OFFSETS:
			var n: Vector2i = c + off
			if n.x < 0 or n.y < 0 or n.x >= w or n.y >= d:
				continue
			var ni := n.y * w + n.x
			if mask[ni] == 1 and out[ni] == 0:
				out[ni] = 1
				queue.append(n)
	return out


## Tiles of distance from the nearest dry land (1 = right by the shore).
static func _distance_from_shore(mask: PackedByteArray, w: int, d: int) -> PackedFloat32Array:
	var dist := PackedFloat32Array()
	dist.resize(w * d)
	dist.fill(INF)
	var queue: Array[Vector2i] = []
	for z in d:
		for x in w:
			if mask[z * w + x] == 0:
				continue
			for off in WorldGrid.DIR_OFFSETS:
				var n: Vector2i = Vector2i(x, z) + off
				if n.x >= 0 and n.y >= 0 and n.x < w and n.y < d and mask[n.y * w + n.x] == 0:
					dist[z * w + x] = 1.0
					queue.append(Vector2i(x, z))
					break
	var head := 0
	while head < queue.size():
		var c: Vector2i = queue[head]
		head += 1
		for off in WorldGrid.DIR_OFFSETS:
			var n: Vector2i = c + off
			if n.x < 0 or n.y < 0 or n.x >= w or n.y >= d:
				continue
			var ni := n.y * w + n.x
			if mask[ni] == 1 and dist[ni] > dist[c.y * w + c.x] + 1.0:
				dist[ni] = dist[c.y * w + c.x] + 1.0
				queue.append(n)
	return dist


# --- The forest -------------------------------------------------------------

static func _make_forest(grid: WorldGrid, noise: FastNoiseLite, protected: PackedByteArray) -> void:
	var w := grid.width
	var d := grid.depth
	for z in d:
		for x in w:
			var cell := Vector2i(x, z)
			var k := grid.get_kind(cell)
			if k == WorldGrid.Kind.LAKE or protected[z * w + x] == 1:
				continue
			var edge := mini(mini(x, z), mini(w - 1 - x, d - 1 - z))
			var t := 0.5 + 0.5 * noise.get_noise_2d(x * 2.0 + 500.0, z * 2.0 + 500.0)
			var band := lerpf(grid.forest_depth_min, grid.forest_depth_max, t)
			if edge < band:
				grid.set_kind(cell, WorldGrid.Kind.FOREST)


static func _scatter_lone_trees(grid: WorldGrid, rng: RandomNumberGenerator, protected: PackedByteArray) -> void:
	var w := grid.width
	var d := grid.depth
	# Distance from the forest, so stragglers thin out as you head into the clearing
	var forest_mask := PackedByteArray()
	forest_mask.resize(w * d)
	for z in d:
		for x in w:
			forest_mask[z * w + x] = 0 if grid.get_kind(Vector2i(x, z)) == WorldGrid.Kind.FOREST else 1
	var dist := _distance_from_shore(forest_mask, w, d)

	for z in d:
		for x in w:
			var cell := Vector2i(x, z)
			var i := z * w + x
			if grid.get_kind(cell) != WorldGrid.Kind.GRASS or protected[i] == 1:
				continue
			var chance := grid.lone_tree_density * maxf(0.0, 1.0 - (dist[i] - 1.0) / 7.0)
			if rng.randf() >= chance:
				continue
			# Don't crowd paths, ramps, cliffs or other trees
			var clear := true
			var level := grid.get_level(cell)
			for dz in range(-1, 2):
				for dx in range(-1, 2):
					var n := cell + Vector2i(dx, dz)
					if not grid.in_bounds(n) or grid.has_tree(n) or grid.get_level(n) != level or grid.get_kind(n) in TREE_BLOCKED_KINDS:
						clear = false
						break
				if not clear:
					break
			if clear:
				grid.set_tree(cell, true)
