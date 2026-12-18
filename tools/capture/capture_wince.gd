extends "res://tools/capture/capture_base.gd"
## A subjugated villager's one-eye wince up close (see Blinker): standing still
## facing the camera with its twitches and goo turned off so only the eyes move,
## one eye squeezing half-shut from the bottom a few times. Prints the crop.


func run() -> void:
	var villager := still_villager()
	player.global_position = villager.global_position + cam.global_basis.x * 1.2
	player.reset_physics_interpolation()
	face_camera(villager)
	villager.visual.set(&"subjugated_twitch", 0.0)
	villager.visual.set(&"subjugated_goo", 0.0)
	villager.visual.set(&"subjugated", true)
	var blinker: Blinker = villager.visual.blinker
	blinker.wince_every = Vector2(0.9, 1.4)
	await settle(90)
	blinker._wince_wait = 0.4
	crop_around([villager.global_position + Vector3.UP * 0.75], Vector2i(64, 48))
	await shoot(240, 1)
	villager.visual.set(&"subjugated", false)
