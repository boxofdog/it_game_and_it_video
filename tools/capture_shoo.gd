extends "res://tools/capture/capture_base.gd"
## Captures a villager being shooed off a building site for review: under
## the map overlook a villager wanders about looking up at the camera; the
## test pond's ghost goes over it (red), a click makes it jump, startled and
## staring up, then look down and scurry off; the ghost turns purple and the
## next click places the pond. Run (not headless) with --fixed-fps 30
## -s res://tools/capture_shoo.gd -- <out dir>; writes frame_0000.png... at
## the game's own low resolution, through the game camera, with cursor look
## and camera drift off.


func _find_spot(grid: WorldGrid) -> Vector2i:
	for r in range(3, 10):
		for x in range(-r, r + 1):
			for z in range(-r, r + 1):
				var c := Vector2i(27, 24) + Vector2i(x, z)
				if grid.objects.can_place(grid, "test_pond", c - Vector2i(1, 0), 0) \
						and grid.objects.can_place(grid, "test_pond", c - Vector2i(1, 3), 0) \
						and grid.objects.can_place(grid, "test_pond", c + Vector2i(2, 0), 0):
					return c
	return Vector2i(-1, -1)


func run() -> void:
	var placer: EntityPlacer = main.find_child("EntityPlacer", true, false)
	var grid: WorldGrid = main.find_child("WorldGrid", true, false)
	var villager: CharacterMotor = main.find_child("TestVillager", true, false)
	var brain: VillagerBrain = villager.get_node("Brain")
	placer.follow_mouse = false
	menu.teleport(Vector2i(27, 21))
	# The villager potters about on open ground a few tiles from the Imp.
	brain.set_mode(VillagerBrain.Mode.MOTIONLESS)
	var spot := _find_spot(grid)
	brain.home = grid.cell_to_world(spot)
	brain.go_home()
	for i in 20: await process_frame

	brain.set_mode(VillagerBrain.Mode.TESTING)
	brain.wander_radius = 2.0
	await shoot(10)
	placer.begin("test_pond")
	await shoot(40)  # flying up; it looks up
	placer.aim_at_world(grid.cell_to_world(spot + Vector2i(-6, 3)))
	brain.stroll_now()
	await shoot(70)  # wandering, eyes up on the camera
	while brain._walking:
		await shoot(1)
	await shoot(10)
	# Slide the ghost across onto wherever it has stopped.
	var at := grid.world_to_cell(villager.global_position)
	var site := at - Vector2i(1, 0)
	for off in [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(2, 0), Vector2i(0, 1), Vector2i(2, 1)]:
		if grid.objects.can_place(grid, "test_pond", at - off, 0):
			site = at - off
			break
	for step in [Vector2i(-4, 2), Vector2i(-2, 1), Vector2i(0, 0)]:
		placer.aim_at_world(grid.cell_to_world(site + step))
		await shoot(14)
	await shoot(16)  # red: someone's in the way
	placer.confirm()  # shoo!
	await shoot(50)
	placer.confirm()
	brain.set_mode(VillagerBrain.Mode.TESTING)
	await shoot(80)
