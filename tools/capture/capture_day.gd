extends "res://tools/capture/capture_base.gd"
## A day at the range as a time-lapse: the world clock runs from 04:00 round
## to 04:00 in 240 frames (6 clock minutes a frame) while the game itself
## plays at real speed, so encode at 20 fps for a real-speed 12 seconds:
## <out>/frame_####.png, with the clock in the corner. Encode it as `video`
## (the mist and clouds make a GIF of it huge).

const FRAMES := 240
const START_HOUR := 4

func run() -> void:
	var clock: WorldClock = root.get_node("GameState").clock
	var door: Node3D = main.find_child("FrontDoor", true, false)
	player.teleport(door.global_position + door.global_basis.z * 2.4 + Vector3(1.2, 0.05, 0))
	(cam as IsoCamera).snap_to_target()
	face_camera(player)
	var stamp := Label.new()
	stamp.position = Vector2(8, 6)
	stamp.add_theme_font_size_override(&"font_size", 20)
	stamp.add_theme_constant_override(&"outline_size", 6)
	stamp.add_theme_color_override(&"font_outline_color", Color.BLACK)
	world.add_child(stamp)
	clock.set_time(START_HOUR, 0)
	await settle(20)
	var minutes := 1440 / FRAMES
	for i in FRAMES:
		var t := (START_HOUR * 60 + i * minutes) % 1440
		clock.set_time(t / 60, t % 60)
		stamp.text = DayCycle.text_of(t)
		# One saved frame in three (20 fps); the rig picks the time up on the
		# first.
		await shoot(3, 3)
	print("captured %d frames" % FRAMES)
