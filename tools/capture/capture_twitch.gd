extends "res://tools/capture/capture_base.gd"
## A subjugated villager twitching (see Twitch): its head snapping to odd
## angles on the ball joint, the torso jerking, an arm flicking. With the
## debug menu's cast toggles the Imp is out of the world and the villager has
## the controls (and the camera). Standing, its spine floppy, facing the camera into
## <out>/stand/, then trudging past side on into <out>/walk/, every second
## frame (30 fps). One eye winces half-shut now and then. The twitches and winces are seeded, so every run is the same. Prints
## crops for encode.sh.


func run() -> void:
	var menu: DebugMenu = root.find_child("DebugMenu", true, false)
	var villager := still_villager()
	var left := -cam.global_basis.x.slide(Vector3.UP).normalized()
	var spot := player.global_position
	menu.set_imp_present(false)
	menu.set_control_villager(true)
	var controller := player.get_node("Controller")
	controller.process_mode = Node.PROCESS_MODE_DISABLED  # inputs go straight to the motor here
	villager.teleport(spot)
	villager.move_direction = Vector3.ZERO
	face_camera(villager)
	cam.snap_to_target()
	villager.visual.twitch.rng.seed = 11
	var blinker: Blinker = villager.visual.blinker
	blinker._rng.seed = 5  # the one-eye wince lands at the same moments every run
	blinker._wince_wait = 1.5
	villager.visual.set(&"subjugated", true)
	await settle(60)
	var base := out_dir
	out_dir = base + "/stand"
	DirAccess.make_dir_recursive_absolute(out_dir)
	frame = 0
	crop_around([villager.global_position + Vector3.UP * 0.5], Vector2i(150, 110))
	await shoot(360, 2)
	out_dir = base + "/walk"
	DirAccess.make_dir_recursive_absolute(out_dir)
	frame = 0
	villager.sprinting = false
	villager.move_direction = left
	await shoot(300, 2)
	villager.move_direction = Vector3.ZERO
	villager.visual.set(&"subjugated", false)
	menu.set_imp_present(true)
	menu.set_control_villager(false)
	out_dir = base
