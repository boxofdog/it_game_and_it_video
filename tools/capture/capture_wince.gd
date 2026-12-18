extends "res://tools/capture/capture_base.gd"
## A subjugated villager's one-eye wince (see Blinker), facing the camera.
## <out>/still/: twitches and goo off so only the eyes move, winces about once
## a second, every frame. <out>/live/: everything on at the game's own rates,
## 12 s every second frame (30 fps, real speed). Seeded, so every run is the
## same. Prints a crop for each.


func run() -> void:
	var villager := still_villager()
	player.global_position = villager.global_position + cam.global_basis.x * 1.2
	player.reset_physics_interpolation()
	face_camera(villager)
	var visual := villager.visual
	var twitch_amount: float = visual.get(&"subjugated_twitch")
	var goo: float = visual.get(&"subjugated_goo")
	visual.set(&"subjugated_twitch", 0.0)
	visual.set(&"subjugated_goo", 0.0)
	visual.set(&"subjugated", true)
	var blinker: Blinker = visual.blinker
	var every := blinker.wince_every
	blinker.wince_every = Vector2(0.9, 1.4)
	await settle(90)
	blinker._wince_wait = 0.4
	var base := out_dir
	out_dir = base + "/still"
	DirAccess.make_dir_recursive_absolute(out_dir)
	crop_around([villager.global_position + Vector3.UP * 0.75], Vector2i(64, 48))
	await shoot(240, 1)
	visual.set(&"subjugated_twitch", twitch_amount)
	visual.set(&"subjugated_goo", goo)
	visual.twitch.rng.seed = 11
	blinker._rng.seed = 5
	blinker.wince_every = every
	await settle(60)
	blinker._wince_wait = 1.0
	out_dir = base + "/live"
	DirAccess.make_dir_recursive_absolute(out_dir)
	frame = 0
	crop_around([villager.global_position + Vector3.UP * 0.75], Vector2i(120, 104))
	await shoot(720, 2)
	visual.set(&"subjugated", false)
	out_dir = base
