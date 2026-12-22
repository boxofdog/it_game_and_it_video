extends "res://tools/capture/capture_base.gd"
## The face keys on the Imp and the test villager side by side, facing the
## camera: cheery, annoyed, wide, sad and scowl (villager), plain between. Also
## the template for a new capture: copy it, keep `run()`. Prints the crop that
## frames both heads, for encode.sh.


func run() -> void:
	var villager := still_villager()
	player.global_position = villager.global_position + cam.global_basis.x * 1.2
	player.reset_physics_interpolation()
	face_camera(player)
	face_camera(villager)
	await settle(90)
	crop_around([player.global_position + Vector3.UP * 0.75, villager.global_position + Vector3.UP * 0.75], Vector2i(150, 80))
	await shoot(60, 2)
	for face in [["cheery", 120], ["annoyed", 90], ["wide", 90], ["sad", 90], ["scowl", 90]]:
		_show(face[0], true)
		await shoot(face[1], 2)
		_show(face[0], false)
		await shoot(40, 2)


func _show(face: String, on: bool) -> void:
	match face:
		"cheery":
			menu.set_imp_cheery(on)
			menu.set_villager_cheery(on)
		"annoyed":
			menu.set_imp_annoyed(on)
			menu.set_villager_annoyed(on)
		"wide":
			menu.set_imp_wide(on)
			menu.set_villager_wide(on)
		"sad":
			menu.set_imp_sad(on)
			menu.set_villager_sad(on)
		"scowl":
			menu.set_villager_scowl(on)
