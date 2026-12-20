extends "res://tools/capture/capture_base.gd"
## The placeholder stick: the Imp walks up to it, picks it up, walks on to a
## villager and pokes it (it jolts, turns to stare and is annoyed), then pokes
## again: it swats the stick out of his hand onto the ground. Daylight
## (14:00), from the game camera, <out>/frame_*.png at 30 fps, real speed;
## prints a crop round the action.

func run() -> void:
	root.get_node("GameState").clock.set_time(14, 0)
	player.get_node("Controller").process_mode = Node.PROCESS_MODE_DISABLED
	player.get_node("IdleFidgets").process_mode = Node.PROCESS_MODE_DISABLED
	var villager: CharacterMotor = main.find_child("TestVillager", true, false)
	villager.get_node("Brain").set_mode(VillagerBrain.Mode.MOTIONLESS)
	var stick: Stick = main.find_child("Stick", true, false)
	await settle(60)  # it lands
	var right := cam.global_basis.x.slide(Vector3.UP).normalized()  # across the screen
	player.teleport(stick.global_position - right * 1.6)
	player.facing_yaw = atan2(-right.x, -right.z)
	villager.teleport(stick.global_position + right * 1.9)
	villager.facing_yaw = player.facing_yaw  # its back to him
	(cam as IsoCamera).snap_to_target()
	await settle(30)
	crop_around([stick.global_position, villager.global_position], Vector2i(320, 200))
	await shoot(16, 2)
	await _walk(right, func() -> bool: return player.hands.nearest_item() != null)
	await shoot(10, 2)
	player.hands.pick_up()
	await shoot(24, 2)
	# Close enough for the stick's tip (about 0.7 m out at full stretch) to land.
	await _walk(right, func() -> bool: return villager.global_position.distance_to(player.global_position) < 0.62 + villager.girth())
	await shoot(16, 2)
	player.hands.use()
	await shoot(50, 2)
	player.hands.use()
	await shoot(80, 2)


## Walk along `dir`, saving frames, until `done` says stop.
func _walk(dir: Vector3, done: Callable) -> void:
	for i in 240:
		if done.call():
			break
		player.move_direction = dir
		await shoot(2, 2)
	player.move_direction = Vector3.ZERO
