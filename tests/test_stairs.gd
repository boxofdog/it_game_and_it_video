extends SceneTree
## Run with --headless --fixed-fps 60 -s res://tests/test_stairs.gd.
## Check final poses (including skeleton modifiers) against the painted flight.

var worst := 0.0
var sampled := {}
var touches := {}
var start: Vector3
var grid: WorldGrid


func _initialize() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	for i in 10: await physics_frame
	var player := main.find_child("Player", true, false) as CharacterMotor
	grid = main.find_child("WorldGrid", true, false)
	player.get_node("Controller").process_mode = Node.PROCESS_MODE_DISABLED
	var visual := player.visual as GlbCharacterVisual
	var skeleton := visual.guard.get_skeleton()
	start = grid.cell_to_world(Vector2i(23, 16)) + Vector3(0.5, 0, -0.5)
	skeleton.skeleton_updated.connect(_sample.bind(skeleton, visual))
	var ok := true
	for sprint in [false, true]:
		for up in [true, false]:
			var cell := Vector2i(23, 17 if up else 12)
			player.teleport(grid.cell_to_world(cell) + Vector3(0.5, 0.05, 0))
			for i in 20: await physics_frame
			player.sprinting = sprint
			player.move_direction = Vector3.FORWARD if up else Vector3.BACK
			var previous := visual._model.global_position.y
			var jump := 0.0
			var crossed := false
			for i in 360:
				await physics_frame
				var y := visual._model.global_position.y
				jump = maxf(jump, absf(y - previous))
				previous = y
				var d := start.z - player.global_position.z
				if (up and d > 2.7) or (not up and d < -0.7):
					crossed = true
					break
			player.move_direction = Vector3.ZERO
			print("up=", up, " sprint=", sprint, " max vertical motion per tick=", jump)
			ok = ok and crossed and jump < (0.115 if sprint else 0.085)
			for i in 40: await physics_frame
	print("Sampled ", sampled, ", contact counts ", touches, ", deepest intrusion ", worst)
	ok = ok and sampled.has(&"clamber") and sampled.has(&"sit_slide") and worst < 0.005
	for part in ["hand.L", "hand.R", "foot.L", "foot.R"]:
		ok = ok and touches.has(part)
	quit(0 if ok else 1)


func _sample(sk: Skeleton3D, visual: GlbCharacterVisual) -> void:
	if visual.current not in [&"clamber", &"sit_slide"]:
		return
	for part in ["hand.L", "hand.R", "foot.L", "foot.R"]:
		var pose := sk.global_transform * sk.get_bone_global_pose(sk.find_bone(part))
		var hand: bool = part.begins_with("hand")
		var tip := pose * Vector3(0, 0.072, 0) if hand else pose.origin
		var d := start.z - tip.z
		if d < 0.0 or d >= 2.0:
			continue
		var tread := floorf(d * grid.stair_count() / 2.0) + 1.0
		var y := start.y + tread * grid.level_height / grid.stair_count()
		var gap := tip.y - (0.08 if hand else 0.035) - y
		sampled[visual.current] = true
		worst = maxf(worst, -gap)
		if absf(gap) < 0.012 and visual.current == &"clamber":
			touches[part] = touches.get(part, 0) + 1
