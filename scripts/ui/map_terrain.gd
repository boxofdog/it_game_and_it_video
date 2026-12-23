class_name MapTerrain
extends RefCounted
## A flat print of the loaded grid. Each tile is four map pixels across.
## Draw once per terrain change, independently of lighting and character motion.

const TILE := 4
const GRASS := [Color("76b777"), Color("a7ce75"), Color("c9db82"), Color("eadd93")]
const FOREST := Color("205649")
const PATH := Color("da9461")
const RIVER := Color("54b9c5")
const DEEP := Color("24628c")
const SHORE := Color("f6d791")
const CLIFF := Color("775142")


static func bake(grid: WorldGrid) -> Image:
	var image := Image.create(grid.width * TILE, grid.depth * TILE, false, Image.FORMAT_RGB8)
	for y in grid.depth:
		for x in grid.width:
			var cell := Vector2i(x, y)
			var tile := Rect2i(cell * TILE, Vector2i.ONE * TILE)
			var level := grid.get_level(cell)
			var kind := grid.get_kind(cell)
			var color := _ground(grid, cell, kind, level)
			var seed_at := hash(cell) & 0xffff
			image.fill_rect(tile, color)
			if kind == WorldGrid.Kind.FOREST or grid.has_tree(cell):
				if grid.has_tree(cell) or seed_at % 3 != 0:
					_pine(image, tile.position, seed_at)
			elif kind == WorldGrid.Kind.LAKE or kind == WorldGrid.Kind.WATER:
				if seed_at % 5 == 0:
					image.fill_rect(Rect2i(tile.position + Vector2i(1, seed_at % 3), Vector2i(2, 1)), color.lightened(0.22))
			elif WorldGrid.is_incline(kind):
				var count := 2 if kind == WorldGrid.Kind.STAIRS else 1
				var across := grid.ramp_direction(cell) in [WorldGrid.Dir.NORTH, WorldGrid.Dir.SOUTH]
				for i in count:
					var stripe := Rect2i(0, i * 2, TILE, 1) if across else Rect2i(i * 2, 0, 1, TILE)
					stripe.position += tile.position
					image.fill_rect(stripe, CLIFF)
			elif seed_at % 4 == 0:
				image.set_pixelv(tile.position + Vector2i(seed_at % 3, 1), color.lightened(0.19))
			# Outline only the high side of a drop. Leave openings at crossings.
			if level > 0 and not WorldGrid.is_incline(kind) and kind != WorldGrid.Kind.WATER:
				for step in WorldGrid.DIR_OFFSETS:
					var next := cell + step
					if grid.get_level(next) >= level or WorldGrid.is_incline(grid.get_kind(next)):
						continue
					var edge := tile
					edge.position += step.max(Vector2i.ZERO) * (TILE - 1)
					edge.size -= step.abs() * (TILE - 1)
					image.fill_rect(edge, CLIFF)
					edge.position -= step
					image.fill_rect(edge, Color("e6b16d"))
	return image


static func _ground(grid: WorldGrid, cell: Vector2i, kind: WorldGrid.Kind, level: int) -> Color:
	if not grid.objects.id_at(cell).is_empty():
		return RIVER if grid.objects.is_inset(cell) else Color("88553c")
	match kind:
		WorldGrid.Kind.FOREST: return FOREST.lightened(0.07 * level)
		WorldGrid.Kind.SAND: return SHORE
		WorldGrid.Kind.PATH: return PATH
		WorldGrid.Kind.WATER: return RIVER
		WorldGrid.Kind.LAKE:
			var depth := grid.get_lake_depth(cell)
			return RIVER.lerp(DEEP, snappedf(clampf(depth / maxf(0.01, grid.lake_max_depth), 0.0, 1.0), 0.25))
		WorldGrid.Kind.RAMP: return Color("e0af72")
		WorldGrid.Kind.STAIRS: return Color("fff0c8")
	return GRASS[clampi(level, 0, GRASS.size() - 1)]


static func _pine(image: Image, at: Vector2i, variant: int) -> void:
	var tip := at + Vector2i(1 + variant % 2, 0)
	var leaf := Color("468968") if variant % 5 < 2 else Color("36765a")
	image.set_pixelv(tip, leaf.lightened(0.14))
	image.set_pixelv(tip + Vector2i.DOWN, leaf)
	image.fill_rect(Rect2i(tip + Vector2i(-1, 2), Vector2i(3, 1)), leaf)
	image.set_pixelv(tip + Vector2i(0, 3), Color("163f39"))
