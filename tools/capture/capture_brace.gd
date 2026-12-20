extends "res://tools/capture/capture_base.gd"
## Walking along scenery with a shoulder pressed to it: the Imp braces an arm
## against the test wall, then against the blank house (both CSG). He walks
## towards the camera along a long side of each, nudging into it. Daylight
## (14:00), from the game camera, <out>/frame_*.png at 30 fps, real speed.

func run() -> void:
	root.get_node("GameState").clock.set_time(14, 0)
	player.get_node("Controller").process_mode = Node.PROCESS_MODE_DISABLED
	player.get_node("IdleFidgets").process_mode = Node.PROCESS_MODE_DISABLED
	still_villager()
	for path in ["Wall/Long", "BlankHouse/Walls"]:
		await _walk_along(main.find_child("Props", true, false).get_node(path) as CSGBox3D)
	print("crop around the middle of the frame (he stays centred)")


## Along a long side of `box` that faces the camera, walking towards it so
## the arm braced on the wall shows beside him.
func _walk_along(box: CSGBox3D) -> void:
	var toward := cam.global_basis.z.slide(Vector3.UP).normalized()
	var half := box.size * 0.5
	var best := Vector3.ZERO
	var best_score := -INF
	for normal: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var n := box.global_basis * normal
		var side_length := absf(normal.cross(Vector3.UP).dot(half)) * 2.0
		var score := n.dot(toward) + side_length  # long sides first, then the nearer
		if score > best_score:
			best = n
			best_score = score
	var along := best.cross(Vector3.UP).normalized()
	if along.dot(toward) < 0.0:
		along = -along
	var depth := absf((box.global_basis.inverse() * best).dot(half))
	var length := absf((box.global_basis.inverse() * along).dot(half))
	var face := box.global_position + best * depth
	face.y = 0.02
	player.teleport(face + best * 0.45 - along * (length - 0.4))
	player.facing_yaw = atan2(-along.x, -along.z)
	(cam as IsoCamera).snap_to_target()
	await settle(30)
	await shoot(10, 2)
	var into := (along - best * 0.35).normalized()
	for i in 360:
		if (player.global_position - face).dot(along) > length - 0.3:
			break
		player.move_direction = into
		await shoot(2, 2)
	player.move_direction = Vector3.ZERO
	await shoot(20, 2)
