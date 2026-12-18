extends "res://tools/capture/capture_base.gd"
## A villager being subjugated by the Imp, start to finish (be_subjugated,
## then the subjugated idle): it starts with its back to us, locks up, rises and
## turns to face him, is crucified, twitches, shakes, its head spins round,
## then it slumps, sinks down and trudges off. The villager wanders as usual
## (Testing); it starts close, so the lock-up shoves it back. The Imp stands
## off to its left and a little beyond it, turned three-quarters to us, so his
## shove, raised arms, hair and thrown-back head show. Every second frame (30
## fps) into <out>/. Prints a crop (both of them) for encode.sh.
## EYES=1 starts the villager facing us and includes the lead-in to lock-up.
## CLAP=1 puts the Imp beyond it facing us, for his face and celebration.


func run() -> void:
	var menu: DebugMenu = root.find_child("DebugMenu", true, false)
	var brain: VillagerBrain = get_first_node_in_group(&"villager_brain")
	var villager := brain.get_parent() as CharacterMotor
	brain.set_mode(VillagerBrain.Mode.TESTING)  # as it would meet him: wandering about
	brain.process_mode = Node.PROCESS_MODE_DISABLED  # held while the scene is set
	var spot := player.global_position
	player.get_node("Controller").process_mode = Node.PROCESS_MODE_DISABLED
	await settle(30)  # the camera settles on its view first
	var toward := (cam.global_position - spot).slide(Vector3.UP).normalized()  # to the camera
	var left := Vector3.UP.cross(toward)  # screen left
	var eyes := OS.get_environment("EYES") == "1"
	var clap := OS.get_environment("CLAP") == "1"
	var imp_at := spot + (left * -0.87 + toward * 0.8 if eyes else left * 0.5 - toward * 1.6 if clap else left - toward * 0.6)
	player.teleport(imp_at)
	await settle(2)  # physics sees him leave first, or the villager pops up onto him and rides along
	villager.teleport(spot)
	var to := spot - imp_at
	player.facing_yaw = atan2(-to.x, -to.z)  # facing it
	villager.facing_yaw = atan2(-toward.x, -toward.z) if eyes else atan2(toward.x, toward.z)
	var shoved := imp_at + to.normalized() * brain.subjugate_distance
	var middle := Node3D.new()  # the camera holds still between them
	root.add_child(middle)
	middle.global_position = (imp_at + shoved) / 2.0
	cam.target = middle
	cam.snap_to_target()
	await settle(60)
	crop_around([imp_at + Vector3.UP * 0.5, shoved + Vector3.UP * 1.2], Vector2i(320, 300) if eyes else Vector2i(300, 200))
	if eyes:
		await shoot(24, 2)
	brain.process_mode = Node.PROCESS_MODE_INHERIT  # it runs the sequence, then wanders off subjugated
	menu.subjugate_villagers()
	await shoot(int(OS.get_environment("SHOTS")) if OS.get_environment("SHOTS") != "" else 780, 2)
	cam.target = player
	middle.queue_free()
