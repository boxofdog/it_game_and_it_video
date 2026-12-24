class_name WispPath
## Where the Imp's wisp can go (VoidBlanket.shoot): the way it's shot, over
## whatever's in between (rivers, cliffs either way, walls), to the furthest
## spot in reach he can stand on.

const STEP := 0.1  # metres between looks at the ground
const NEAREST := 2.0  # no shorter hop than this
const LEVEL := 0.1  # ground no further off than this (metres) is level


## Where he'd end up, shot along `way` (flat, length 1): the furthest good spot
## within `reach` metres, or else the nearest past that up to `furthest`, with
## `room` metres of level ground all round. Null if there's none.
static func landing(motor: CharacterMotor, way: Vector3, reach: float, furthest: float, room: float) -> Variant:
	var grid := motor.get_tree().get_first_node_in_group(&"world_grid") as WorldGrid
	if grid == null:
		return null
	var full := roundi(reach / STEP)
	for i: int in range(full, roundi(NEAREST / STEP) - 1, -1) + range(full + 1, roundi(furthest / STEP) + 1):
		var spot: Variant = _spot(motor, grid, motor.global_position + way * i * STEP, room)
		if spot is Vector3:
			return spot
	return null


## How far (metres, up to `most`) the ground back from `spot` against `way`
## stays level with it.
static func level_back(motor: CharacterMotor, spot: Vector3, way: Vector3, most: float) -> float:
	var grid := motor.get_tree().get_first_node_in_group(&"world_grid") as WorldGrid
	var s := STEP
	while s <= most and absf(_top(motor, grid, spot - way * s) - spot.y) < LEVEL:
		s += STEP
	return minf(s - STEP, most)


## The way from `from` to `to`: a shallow arc, `least` metres high in the
## middle, or as much higher (up to `most`) as it takes to clear what's in
## between by `girth`; past that it goes straight up and over.
static func arc(motor: CharacterMotor, from: Vector3, to: Vector3, least: float, most: float, girth: float) -> Curve3D:
	var grid := motor.get_tree().get_first_node_in_group(&"world_grid") as WorldGrid
	var n := maxi(ceili(Vector2(to.x - from.x, to.z - from.z).length() / STEP), 2)
	var clear := PackedFloat32Array()  # as low as it can go, at each step
	var high := least
	for i in n + 1:
		var u := float(i) / n
		clear.append(_top(motor, grid, from.lerp(to, u)) + girth + 0.12 * sin(PI * u))
		if i > 0 and i < n:
			high = maxf(high, (clear[i] - lerpf(from.y, to.y, u)) / (4.0 * u * (1.0 - u)))
	high = minf(high, most)
	var path := Curve3D.new()
	path.bake_interval = 0.05
	for i in n + 1:
		var u := float(i) / n
		var at := from.lerp(to, u) + Vector3.UP * 4.0 * high * u * (1.0 - u)
		if i > 0 and i < n:
			for j in range(maxi(i - 12, 0), mini(i + 12, n) + 1):
				at.y = maxf(at.y, clear[j] - 6.0 * maxf(absi(i - j) * STEP - girth, 0.0))
		path.add_point(at)
	return path


## Straight from `from` to `to` in an arc `high` metres high in the middle.
static func lob(from: Vector3, to: Vector3, high: float) -> Curve3D:
	var path := Curve3D.new()
	path.bake_interval = 0.05
	for i in 13:
		var u := i / 12.0
		path.add_point(from.lerp(to, u) + Vector3.UP * 4.0 * high * u * (1.0 - u))
	return path


## The ground under `at` if he can stand there (null if not): dry, open, clear
## of walls, trees and people, and level for `room` metres round.
static func _spot(motor: CharacterMotor, grid: WorldGrid, at: Vector3, room: float) -> Variant:
	var cell := grid.world_to_cell(at)
	if not grid.is_walkable(cell):
		return null
	var ground := grid.cell_to_world(cell).y
	var spot := Vector3(at.x, _top(motor, grid, at), at.z)
	if absf(spot.y - ground) > 0.65 or grid.get_water_depth_at(Vector3(at.x, ground, at.z)) > 0.2:
		return null
	for side: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		if absf(_top(motor, grid, at + side * room) - spot.y) > LEVEL:
			return null
	if motor.test_move(Transform3D(motor.global_basis, spot + Vector3.UP * 0.06), Vector3.ZERO, null, 0.02, true):
		return null
	return spot


## The top of whatever's at `at`: ground, water, a wall.
static func _top(motor: CharacterMotor, grid: WorldGrid, at: Vector3) -> float:
	var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x, motor.global_position.y + 12.0, at.z), Vector3(at.x, motor.global_position.y - 12.0, at.z), 1, [motor.get_rid()])
	var hit := motor.get_world_3d().direct_space_state.intersect_ray(ray)
	var top: float = hit.position.y if hit else motor.global_position.y
	var cell := grid.world_to_cell(at)
	match grid.get_kind(cell):
		WorldGrid.Kind.WATER:
			top = maxf(top, grid.global_position.y + grid.get_level(cell) * grid.level_height - grid.water_drop)
		WorldGrid.Kind.LAKE:
			top = maxf(top, grid.global_position.y + grid.lake_surface)
	return top
