class_name WorldSnapshot
extends RefCounted
## Capture all layers, including procedural results. Changing the generator
## later must not silently reshape an existing village.

static func capture(grid: WorldGrid) -> Dictionary:
	return {
		"map": grid.height_map.resource_path if grid.height_map else "",
		"width": grid.width, "depth": grid.depth, "seed": str(grid.world_seed),
		"level": Array(grid._level), "kind": Array(grid._kind),
		"direction": Array(grid._ramp_dir), "index": Array(grid._ramp_idx),
		"length": Array(grid._ramp_len), "water": Array(grid._lake_depth),
		"tree": Array(grid._tree), "objects": grid.objects.to_dict()
	}


static func integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and value >= low and value <= high and value == int(value)


## Stage everything off-tree. Never replace the live terrain, objects or
## villagers if a tile or even the last footprint in the file is invalid.
static func restore(grid: WorldGrid, data: Dictionary) -> bool:
	var map := grid.height_map.resource_path if grid.height_map else ""
	if not data.get("map") is String or data.map != map:
		return false
	if not integer(data.get("width"), grid.width, grid.width) or not integer(data.get("depth"), grid.depth, grid.depth):
		return false
	if not data.get("seed") is String or not data.seed.is_valid_int():
		return false
	var n := grid.width * grid.depth
	for key in ["level", "kind", "direction", "index", "length", "water", "tree"]:
		if not data.get(key) is Array or data[key].size() != n:
			return false
	for i in n:
		if not integer(data.level[i], -32768, 32767) or not integer(data.kind[i], 0, WorldGrid.Kind.size() - 1):
			return false
		if not integer(data.direction[i], 0, 3) or not integer(data.length[i], 1, 255) or not integer(data.index[i], 0, int(data.length[i]) - 1):
			return false
		var water: Variant = data.water[i]
		if not integer(data.tree[i], 0, 1) or not (water is int or water is float) or not is_finite(water) or water < 0 or water > 1e6:
			return false
	var stage := WorldGrid.new()
	stage.width = grid.width
	stage.depth = grid.depth
	stage._level = PackedInt32Array(data.level)
	stage._kind = PackedByteArray(data.kind)
	stage._tree = PackedByteArray(data.tree)
	stage.objects.reserved = grid.objects.reserved
	if not stage.objects.read_records(stage, data.get("objects")):
		stage.free()
		return false
	grid.objects.clear()
	grid.objects = stage.objects
	grid._level = stage._level
	grid._kind = stage._kind
	grid._tree = stage._tree
	stage.free()
	grid._ramp_dir = PackedByteArray(data.direction)
	grid._ramp_idx = PackedByteArray(data.index)
	grid._ramp_len = PackedByteArray(data.length)
	grid._lake_depth = PackedFloat32Array(data.water)
	grid._restoring = true
	grid.world_seed = int(data.seed)
	grid._restoring = false
	grid._reload_queued = false  # seed setter must not regenerate over the snapshot
	grid.objects.spawn_all(grid)
	grid.rebuild()
	return true
