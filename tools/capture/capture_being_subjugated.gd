extends "res://tools/capture/capture_base.gd"
## A villager being subjugated by the Imp, start to finish (be_subjugated,
## then the subjugated idle): it starts side on to him, locks up, rises and
## turns to face him, is crucified, twitches, shakes, its head spins round,
## then it slumps, sinks down and trudges off. The villager wanders as usual
## (Testing); it starts close, so the lock-up shoves it back. The camera is on the villager; the Imp
## stands in front of it, his back to us. Every second frame (30
## fps) into <out>/. Prints a crop for encode.sh.


func run() -> void:
	var menu: DebugMenu = root.find_child("DebugMenu", true, false)
	var brain: VillagerBrain = get_first_node_in_group(&"villager_brain")
	var villager := brain.get_parent() as CharacterMotor
	brain.set_mode(VillagerBrain.Mode.TESTING)  # as it would meet him: wandering about
	brain.process_mode = Node.PROCESS_MODE_DISABLED  # held while the scene is set
	var spot := player.global_position
	player.get_node("Controller").process_mode = Node.PROCESS_MODE_DISABLED
	await settle(30)  # the camera settles on its view first
	var left := -cam.global_basis.x.slide(Vector3.UP).normalized()
	var toward := cam.global_basis.z.slide(Vector3.UP).normalized()
	player.teleport(spot + toward * 1.1 + left * 0.4)  # close in front: the lock-up shoves it back
	await settle(2)  # physics sees him leave first, or the villager pops up onto him and rides along
	villager.teleport(spot)
	player.facing_yaw = atan2(toward.x, toward.z)  # his back to us, facing it
	villager.facing_yaw = atan2(-left.x, -left.z)  # side on to him: it turns to face him
	cam.target = villager
	cam.snap_to_target()
	await settle(60)
	crop_around([villager.global_position + Vector3.UP * 0.9], Vector2i(240, 180))
	brain.process_mode = Node.PROCESS_MODE_INHERIT  # it runs the sequence, then wanders off subjugated
	menu.subjugate_villagers()
	await shoot(int(OS.get_environment("SHOTS")) if OS.get_environment("SHOTS") != "" else 780, 2)
	cam.target = player
