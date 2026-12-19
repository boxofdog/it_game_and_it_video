extends "res://tools/capture/capture_base.gd"
## A subjugated villager cleansed (see CleanseSequence): side on, facing
## screen left (so the fall back reads in profile), its head snaps back as if shot and it whips over into a ragdoll, rolls
## onto its back, blinks twice (white eyes shutting, its own opening) and gets
## up. The Imp is out of frame. Every second frame (30 fps) into <out>/.
## Prints the crop.


func run() -> void:
	var brain: VillagerBrain = get_first_node_in_group(&"villager_brain")
	var villager := brain.get_parent() as CharacterMotor
	brain.set_mode(VillagerBrain.Mode.MOTIONLESS)  # stays where it gets up
	brain.process_mode = Node.PROCESS_MODE_DISABLED  # held while the scene is set
	player.get_node("Controller").process_mode = Node.PROCESS_MODE_DISABLED
	var spot := player.global_position
	await settle(30)
	var toward := (cam.global_position - spot).slide(Vector3.UP).normalized()  # to the camera
	var middle := Node3D.new()  # the camera holds still on the spot
	root.add_child(middle)
	var left := Vector3.UP.cross(toward)  # screen left
	middle.global_position = spot - left * 0.4
	cam.target = middle
	player.teleport(spot + left * 4.0)
	await settle(2)
	villager.teleport(spot)
	villager.facing_yaw = atan2(-left.x, -left.z)  # facing screen left: it falls to the right
	villager.visual.set(&"subjugated", true)
	cam.snap_to_target()
	await settle(90)
	brain.process_mode = Node.PROCESS_MODE_INHERIT
	crop_around([spot - left * 0.4 + Vector3.UP * 0.4], Vector2i(200, 150))
	await shoot(20, 2)
	brain.cleanse()
	await shoot(int(OS.get_environment("SHOTS")) if OS.get_environment("SHOTS") != "" else 600, 2)
