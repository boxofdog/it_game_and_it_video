extends SceneTree
## Run with --headless --fixed-fps 60 -s res://tests/test_range.gd.
## The test range has every station, and its walls, house, villager, river,
## cliff and forest stop the player.

var failures := 0
var player: CharacterMotor
var grid: WorldGrid


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i in 10: await physics_frame
	player = main.find_child("Player", true, false)
	player.get_node("Controller").process_mode = Node.PROCESS_MODE_DISABLED
	player.get_node("IdleFidgets").process_mode = Node.PROCESS_MODE_DISABLED
	grid = main.find_child("WorldGrid", true, false)

	print("Stations")
	var count := {}
	for z in grid.depth:
		for x in grid.width:
			var k := grid.get_kind(Vector2i(x, z))
			count[k] = count.get(k, 0) + 1
	for k in [WorldGrid.Kind.WATER, WorldGrid.Kind.LAKE, WorldGrid.Kind.FOREST, WorldGrid.Kind.RAMP, WorldGrid.Kind.STAIRS, WorldGrid.Kind.SAND, WorldGrid.Kind.PATH]:
		check(count.get(k, 0) > 0, "the map has %s (%d tiles)" % [WorldGrid.Kind.keys()[k].to_lower(), count.get(k, 0)])
	var edge_open := 0
	for i in grid.width:
		for c in [Vector2i(i, 0), Vector2i(i, grid.depth - 1)]:
			if grid.get_kind(c) not in [WorldGrid.Kind.FOREST, WorldGrid.Kind.LAKE, WorldGrid.Kind.WATER]: edge_open += 1
	for i in grid.depth:
		for c in [Vector2i(0, i), Vector2i(grid.width - 1, i)]:
			if grid.get_kind(c) not in [WorldGrid.Kind.FOREST, WorldGrid.Kind.LAKE, WorldGrid.Kind.WATER]: edge_open += 1
	check(edge_open == 0, "forest, lake and river close off every edge (%d open)" % edge_open)
	var deep := false
	for z in grid.depth:
		for x in grid.width:
			if grid.get_lake_depth(Vector2i(x, z)) > grid.deadly_depth + 0.5: deep = true
	check(deep, "the lake shelves into deadly depths")
	var tv: CharacterMotor = main.find_child("TestVillager", true, false)
	check(tv is CharacterMotor, "a villager stands in the range")
	check(absf(angle_difference(tv.visual.global_rotation.y, PI)) < 0.01, "facing the camera, toward spawn (%.0f deg)" % rad_to_deg(tv.visual.global_rotation.y))
	check(grid.get_level(Vector2i(27, 10)) == 1 and grid.get_level(Vector2i(27, 20)) == 0, "a plateau with a cliff below it")

	print("Collisions")
	var villager: CharacterMotor = main.find_child("TestVillager", true, false)
	villager.get_node("Brain").set_mode(VillagerBrain.Mode.STATIC)  # it wanders by default
	await physics_frame
	var v_at := villager.global_position
	await _walk(Vector3(9, 0.05, 6.5), Vector3(0, 0, 1))
	check(player.global_position.z < 9.25 - 0.25, "the wall stops him (%.2f short of it)" % (9.25 - player.global_position.z))
	await _walk(Vector3(3.5, 0.05, 7.0), Vector3(-1, 0, 0))
	check(player.global_position.x > 0.25, "the house stops him (%.2f short of it)" % player.global_position.x)
	await _walk(v_at + Vector3(0, 0.05, -3), Vector3(0, 0, 1))
	var apart := Vector2(player.global_position.x - v_at.x, player.global_position.z - v_at.z).length()
	check(apart > 0.6, "the villager stops him (%.2f m apart)" % apart)
	check(villager.global_position.distance_to(v_at) < 0.05, "and stays put")
	await _walk(Vector3(-2, 0.05, -5), Vector3(-1, 0, 0))
	check(player.global_position.x > -5.0, "the river stops him at its bank (x %.2f)" % player.global_position.x)
	await _walk(Vector3(4.5, 0.05, -7), Vector3(0, 0, -1))
	check(player.global_position.z > -10.0, "the cliff stops him from below (z %.2f)" % player.global_position.z)
	await _walk(Vector3(4.5, 1.3, -16), Vector3(0, 0, -1))
	check(player.global_position.z > -20.0, "the forest stops him (z %.2f)" % player.global_position.z)

	print("ALL PASSED" if failures == 0 else "FAILED: %d" % failures)
	quit(1 if failures > 0 else 0)


## Walk from a point in a direction for three seconds.
func _walk(from: Vector3, dir: Vector3) -> void:
	player.teleport(from)
	for i in 10: await physics_frame
	player.move_direction = dir
	for i in 180: await physics_frame
	player.move_direction = Vector3.ZERO
	for i in 20: await physics_frame
